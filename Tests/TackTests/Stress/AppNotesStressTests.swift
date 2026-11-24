import Foundation
import Testing
@testable import swift_executable

@MainActor
@Suite(Stress.enabled)
struct AppNotesStressTests {
    private let tmp: TemporaryDirectory

    init() throws { tmp = try TemporaryDirectory() }

    /// The central store behaves like a plain dictionary however saves and deletions interleave,
    /// and its backup always holds the version from before the last save. Checked after every
    /// single save against an in-memory model of what the store should hold.
    @Test func randomEditsMatchADictionary() throws {
        var rng = Stress.generator()
        let url = tmp.url.appendingPathComponent("appnotes.json")
        let backup = url.appendingPathExtension("backup")
        let keys = (0..<50).map { _ in "com.example.\(rng.text(maxPieces: 3))|\(rng.text(maxPieces: 6))" }
        var model: [String: Note] = [:]
        for run in 0..<Stress.iterations {
            let before = model
            let existed = FileManager.default.fileExists(atPath: url.path)
            let key = rng.pick(keys)
            let note = rng.note()
            try AppNotes.save(key: key, note: note, to: url)
            model[key] = note.isDeletion ? nil : note

            try #require(try AppNotes.all(from: url) == model, "\(Stress.at(run)): the store drifted from what was saved")
            if existed {
                try #require(try AppNotes.all(from: backup) == before, "\(Stress.at(run)): the backup isn't the previous version")
            }
        }
    }
}
