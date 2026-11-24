import Foundation
import Testing
@testable import swift_executable

@MainActor
@Suite(Stress.enabled)
struct NoteStoreStressTests {
    private let tmp: TemporaryDirectory

    init() throws { tmp = try TemporaryDirectory() }

    /// Any note a caller can hand the store comes back exactly as it went in — or, empty, not at all.
    @Test func randomNotesSurviveSaveAndLoad() throws {
        var rng = Stress.generator()
        let folder = tmp.url.path
        defer { NotePreferences.shared.forgetFolder(folder) }  // save() indexes the shared domain
        for run in 0..<Stress.iterations {
            let note = rng.note()
            try NoteStore.save(folder: folder, note: note)
            let loaded = try NoteStore.load(folder: folder)
            try #require(loaded == (note.isDeletion ? nil : note), "\(Stress.at(run)): \(note)")
        }
    }

    /// A file Tack can't read is never overwritten, however it was damaged: the save is refused,
    /// the bytes stay as they were, and the recovery copy holds the same bytes.
    @Test func damagedFilesAreNeverOverwritten() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let folder = tmp.url.appendingPathComponent("\(run)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = NoteStore.fileURL(forFolder: folder.path)
            var note = rng.note()
            if note.isDeletion { note.text = "x" }
            var bytes = [UInt8](try JSONEncoder().encode(note))
            rng.damage(&bytes)
            let damaged = Data(bytes)
            try damaged.write(to: url)

            do {
                _ = try NoteStore.load(folder: folder.path)
                continue  // the damage still decodes as a note: nothing unreadable to protect
            } catch NotePersistenceError.invalidJSON(_, let recovery, _) {
                let copy = try #require(recovery, "\(Stress.at(run)): no recovery copy")
                try #require(try Data(contentsOf: copy) == damaged, "\(Stress.at(run)): the recovery copy differs")
            }
            #expect(throws: (any Error).self, "\(Stress.at(run)): saving over a damaged file") {
                try NoteStore.save(folder: folder.path, note: Note(text: "new", dx: 0, dy: 0))
            }
            try #require(try Data(contentsOf: url) == damaged, "\(Stress.at(run)): a damaged file was rewritten")
        }
    }

    /// A note far bigger than anyone types — a pasted log — still survives the store whole.
    @Test func hugeNoteSurvives() throws {
        var rng = Stress.generator()
        let folder = tmp.url.path
        defer { NotePreferences.shared.forgetFolder(folder) }
        let note = Note(text: rng.text(pieces: 200_000) + "end", dx: 0, dy: 0)
        try NoteStore.save(folder: folder, note: note)
        #expect(try NoteStore.load(folder: folder) == note)
    }
}
