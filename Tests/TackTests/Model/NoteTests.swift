import Foundation
import Testing
@testable import swift_executable

@MainActor
struct NoteTests {
    /// The no-migration guarantee, same shape as the key-format one: a note written before
    /// resizing existed must still decode, and say nothing about its size rather than 0x0.
    @Test func sizeIsOptional() throws {
        let old = #"{"text":"hi","dx":12,"dy":34}"#.data(using: .utf8)!
        let n = try JSONDecoder().decode(Note.self, from: old)  // a pre-resize note should still decode
        #expect(n.w == nil && n.h == nil, "a missing size should decode as nil, not zero: \(n)")
        #expect(n.font == nil, "a pre-font note should say nothing about its face: \(n)")
        #expect(n.text == "hi" && n.dx == 12, "the rest of the note should survive: \(n)")

        let sized = Note(text: "hi", dx: 1, dy: 2, color: nil, w: 300, h: 240)
        let data = try JSONEncoder().encode(sized)
        #expect(try JSONDecoder().decode(Note.self, from: data) == sized, "size should round-trip")
    }

    /// Issue #13: a save must not write the old words over a file a script has rewritten.
    @Test func mergeKeepsNewerFile() {
        let seen = Note(text: "old", dx: 1, dy: 1)
        let disk = Note(text: "from the script", dx: 1, dy: 1)
        let dragged = Note(text: "old", dx: 50, dy: 60)
        let merged = Note.merge(mine: dragged, seen: seen, disk: disk)
        #expect(merged.text == "from the script", "a drag keeps the file's words")
        #expect(merged.dx == 50 && merged.dy == 60, "and still moves the note")

        let typed = Note(text: "typed now", dx: 1, dy: 1)
        #expect(Note.merge(mine: typed, seen: seen, disk: disk) == typed, "what the user typed wins")

        // Each field on its own: the user recolours while a script rewrites the text.
        var recoloured = seen
        recoloured.color = "AEC6FF"
        let both = Note.merge(mine: recoloured, seen: seen, disk: disk)
        #expect(both.text == "from the script" && both.color == "AEC6FF", "both changes survive: \(both)")
        #expect(Note.merge(mine: dragged, seen: seen, disk: seen) == dragged, "nobody else wrote: as is")
        #expect(Note.merge(mine: dragged, seen: nil, disk: disk) == dragged, "nothing seen yet: as is")
        #expect(Note.merge(mine: dragged, seen: seen, disk: nil) == dragged, "file gone: as is")
    }
}
