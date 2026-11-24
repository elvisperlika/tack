import Foundation
import Testing
@testable import swift_executable

@MainActor
struct ReleaseNotesTests {
    private let tmp: TemporaryDirectory

    init() throws { tmp = try TemporaryDirectory() }

    @Test func listing() throws {
        for (name, text) in [
            ("1.9.0.md", "nine"), ("1.11.0.md", "eleven"), ("1.10.0.md", "ten"),
            ("next.md", "x"), ("README.md", "x"), ("notes.txt", "x"),
        ] {
            try text.write(to: tmp.url.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let all = ReleaseNotes.all(in: tmp.url)
        #expect(all.map(\.version) == ["1.11.0", "1.10.0", "1.9.0"], "versions sort as numbers, strays are skipped")
        #expect(all.first?.text == "eleven", "a release carries its file's text")
        #expect(ReleaseNotes.all(in: tmp.url.appendingPathComponent("missing")).isEmpty, "no folder, no releases")
        #expect(ReleaseNotes.all(in: nil).isEmpty, "no bundle folder, no releases")
    }

    @Test func opensOncePerVersion() {
        let r = [Release(version: "1.11.0", text: "x")]
        #expect(ReleaseNotes.shouldOpen(installed: "1.11.0", lastOpened: "1.10.0", available: r), "a new version with notes opens")
        #expect(ReleaseNotes.shouldOpen(installed: "1.11.0", lastOpened: nil, available: r), "a fresh install opens too")
        #expect(!ReleaseNotes.shouldOpen(installed: "1.11.0", lastOpened: "1.11.0", available: r), "only once per version")
        #expect(
            !ReleaseNotes.shouldOpen(installed: "1.11.1", lastOpened: "1.11.0", available: r),
            "a version without a file opens nothing")
    }
}
