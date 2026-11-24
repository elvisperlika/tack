import Foundation
import Testing
@testable import swift_executable

@MainActor
struct NoteStoreTests {
    private let tmp: TemporaryDirectory
    private var dir: URL { tmp.url }

    init() throws { tmp = try TemporaryDirectory() }

    @Test func roundTrip() throws {
        let folder = dir.path
        let n = Note(text: "hello", dx: 12, dy: 34)
        try NoteStore.save(folder: folder, note: n)
        #expect(try NoteStore.load(folder: folder) == n, "round-trip mismatch")

        try NoteStore.save(folder: folder, note: Note(text: "", dx: 12, dy: 34))
        #expect(try NoteStore.load(folder: folder) == nil, "empty text should delete the note")
        #expect(
            !FileManager.default.fileExists(atPath: NoteStore.fileURL(forFolder: folder).path),
            "file should be gone")
    }

    @Test func corruptJSONIsPreserved() throws {
        let url = NoteStore.fileURL(forFolder: dir.path)
        let corrupt = Data("{recover me".utf8)
        try corrupt.write(to: url)

        do {
            _ = try NoteStore.load(folder: dir.path)
            Issue.record("invalid JSON must not look like a missing note")
        } catch NotePersistenceError.invalidJSON(_, let recovery, _) {
            let copy = try #require(recovery, "invalid JSON should get a recovery copy")
            #expect((try? Data(contentsOf: copy)) == corrupt, "recovery copy changed the data")
        } catch {
            Issue.record("unexpected persistence error: \(error)")
        }

        #expect(throws: (any Error).self, "saving must not overwrite invalid JSON") {
            try NoteStore.save(folder: dir.path, note: Note(text: "new", dx: 1, dy: 2))
        }
        #expect((try? Data(contentsOf: url)) == corrupt, "invalid original must remain untouched")
    }

    @Test func writeFailureIsReported() {
        let missing = dir.appendingPathComponent("gone").appendingPathComponent("missing")
        do {
            try NoteStore.save(folder: missing.path, note: Note(text: "nope", dx: 1, dy: 2))
            Issue.record("an unwritable destination must throw")
        } catch NotePersistenceError.write(let url, _) {
            #expect(url == NoteStore.fileURL(forFolder: missing.path), "error should name the file")
        } catch {
            Issue.record("unexpected persistence error: \(error)")
        }
    }
}
