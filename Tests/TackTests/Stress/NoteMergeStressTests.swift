import Testing
@testable import swift_executable

@MainActor
@Suite(Stress.enabled)
struct NoteMergeStressTests {
    /// Few values per field, so that the user, the file and what Tack last saw often agree.
    private func variant(of note: Note, _ rng: inout SeededGenerator) -> Note {
        var n = note
        if Bool.random(using: &rng) { n.text = rng.pick(["old", "typed", "scripted", ""]) }
        if Bool.random(using: &rng) { n.color = rng.pick([nil, "FFEB73", "AEC6FF"]) }
        if Bool.random(using: &rng) { n.font = rng.pick([nil] + NoteFont.allCases.map(\.rawValue)) }
        if Bool.random(using: &rng) { n.dx = rng.halfPoints() }
        return n
    }

    /// Field by field the merge keeps every change the user made, keeps everybody else's change
    /// where the user made none, invents nothing, and leaves the note where the user put it.
    @Test func mergeKeepsEveryEditAndInventsNothing() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let seen = variant(of: Note(text: "old", dx: 0, dy: 0), &rng)
            let mine = variant(of: seen, &rng), disk = variant(of: seen, &rng)
            let merged = Note.merge(mine: mine, seen: seen, disk: disk)
            let at = "\(Stress.at(run)): mine \(mine), seen \(seen), disk \(disk) -> \(merged)"

            try #require(merged.dx == mine.dx && merged.dy == mine.dy && merged.w == mine.w && merged.h == mine.h, "\(at)")
            func check<T: Equatable>(_ field: KeyPath<Note, T>) throws {
                let kept = mine[keyPath: field] != seen[keyPath: field] ? mine : disk
                try #require(merged[keyPath: field] == kept[keyPath: field], "\(at)")
            }
            try check(\.text)
            try check(\.color)
            try check(\.font)
        }
    }
}
