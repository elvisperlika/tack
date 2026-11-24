import Foundation
import Testing
@testable import swift_executable

@MainActor
struct StoredNoteTests {
    private let tmp: TemporaryDirectory

    init() throws { tmp = try TemporaryDirectory() }

    /// The Tack window's list: app notes and Finder notes together, from a real folder with a note
    /// and one that has gone since it was indexed.
    @Test func listMergesBothStores() throws {
        let url = tmp.url.appendingPathComponent("appnotes.json")
        try AppNotes.save(key: "com.apple.Terminal|/dev/ttys003", note: Note(text: "b", dx: 3, dy: 4), to: url)
        let folder = tmp.url.appendingPathComponent("Documents")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try NoteStore.save(folder: folder.path, note: Note(text: "finder", dx: 5, dy: 6))
        defer { NotePreferences.shared.forgetFolder(folder.path) }  // save() indexes the shared domain

        let merged = StoredNote.list(
            appNotes: try AppNotes.all(from: url),
            folders: [folder.path, tmp.url.appendingPathComponent("gone").path])
        try #require(
            merged.map(\.key) == [
                Container.key(path: [FinderContainer.bundleID, folder.path], level: 1),
                "com.apple.Terminal|/dev/ttys003",
            ], "both stores merge, sorted case-insensitively, and an unreachable folder drops out")
        #expect(merged[0].folder == folder.path, "a Finder note knows the folder to write back to")
        #expect(merged[1].folder == nil, "an app note has no folder")
        #expect(merged[0].note.text == "finder" && merged[1].note.text == "b", "notes survive the merge")

        try merged[0].save(Note(text: "", dx: 5, dy: 6))
        #expect(try NoteStore.load(folder: folder.path) == nil, "a StoredNote deletes through its own store")
    }
}
