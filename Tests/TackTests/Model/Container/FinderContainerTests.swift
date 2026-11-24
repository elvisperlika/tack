import Foundation
import Testing
@testable import swift_executable

@MainActor
struct FinderContainerTests {
    private let tmp: TemporaryDirectory

    init() throws { tmp = try TemporaryDirectory() }

    @Test func roundTrip() throws {
        let c = FinderContainer(folder: tmp.url.path)
        #expect(c.path == ["com.apple.finder", tmp.url.path], "finder path wrong: \(c.path)")

        // A folder note can't be promoted: it lives in a .tack.json *inside* the folder,
        // so level 0 ("all of Finder") would have no file to live in.
        #expect(c.minLevel == 1, "Finder should not offer promotion")
        #expect(c.finestLevel == 1, "finder path should be two components")

        let n = Note(text: "hi", dx: 1, dy: 2)
        try c.write(n, at: 1)
        let hit = try #require(try c.load(), "finder note should round-trip")
        #expect(hit.note == n && hit.level == 1, "finder round-trip mismatch: \(hit)")

        try c.write(Note(text: "", dx: 1, dy: 2), at: 1)
        #expect(try c.load() == nil, "empty text should delete the folder note")
    }
}
