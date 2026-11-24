import Foundation
import Testing
@testable import swift_executable

@MainActor
struct AppNotesTests {
    private let tmp: TemporaryDirectory
    private var url: URL { tmp.url.appendingPathComponent("appnotes.json") }

    init() throws { tmp = try TemporaryDirectory() }

    @Test func roundTrip() throws {
        let key = "com.example.app|window"
        let n = Note(text: "hello", dx: 12, dy: 34)
        try AppNotes.save(key: key, note: n, to: url)
        #expect(try AppNotes.load(key: key, from: url) == n, "app note round-trip mismatch")

        try AppNotes.save(key: key, note: Note(text: "", dx: 12, dy: 34), to: url)
        #expect(try AppNotes.load(key: key, from: url) == nil, "empty text should delete the app note")
    }

    @Test func listsEveryKey() throws {
        #expect(try AppNotes.all(from: url).isEmpty, "no file yet is an empty list, not an error")
        try AppNotes.save(key: "com.apple.Preview|Report.pdf", note: Note(text: "a", dx: 1, dy: 2), to: url)
        try AppNotes.save(key: "com.apple.Terminal|/dev/ttys003", note: Note(text: "b", dx: 3, dy: 4), to: url)
        let all = try AppNotes.all(from: url)
        #expect(
            all.keys.sorted() == ["com.apple.Preview|Report.pdf", "com.apple.Terminal|/dev/ttys003"],
            "every stored key is listed")
        #expect(all["com.apple.Preview|Report.pdf"]?.text == "a", "notes come back whole")

        try AppNotes.save(key: "com.apple.Preview|Report.pdf", note: Note(text: "", dx: 1, dy: 2), to: url)
        #expect(
            try AppNotes.all(from: url).keys.sorted() == ["com.apple.Terminal|/dev/ttys003"],
            "a deleted note leaves the list")
    }

    @Test func stableKeyMigration() throws {
        let legacy = "com.example.app|old-title|tab-id"
        let stable = "com.example.app|tab-id"
        let n = Note(text: "migrate me", dx: 12, dy: 34)
        try AppNotes.save(key: legacy, note: n, to: url)

        #expect(try AppNotes.load(key: stable, migrating: legacy, from: url) == n, "legacy note should migrate")
        #expect(try AppNotes.load(key: stable, from: url) == n, "migrated note should use the stable key")
        #expect(try AppNotes.load(key: legacy, from: url) == nil, "legacy title-dependent key should be removed")
    }

    @Test func backupKeepsPreviousVersion() throws {
        let old = Note(text: "first", dx: 1, dy: 2)
        let new = Note(text: "second", dx: 3, dy: 4)
        try AppNotes.save(key: "old", note: old, to: url)
        try AppNotes.save(key: "new", note: new, to: url)
        #expect(try AppNotes.load(key: "new", from: url) == new, "the current file should contain the new value")
        #expect(
            try AppNotes.load(key: "old", from: url.appendingPathExtension("backup")) == old,
            "the backup should preserve the previous complete value")
    }
}
