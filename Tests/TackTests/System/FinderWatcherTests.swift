import Foundation
import Testing
@testable import swift_executable

@MainActor
struct FinderWatcherTests {
    @Test func replyParsing() {
        let hit = FinderWatcher.parse("/Users/me/a|b/|61,288,1221,1033")
        #expect(hit?.path == "/Users/me/a|b/", "a bar in a folder name is part of the path")
        #expect(
            hit?.bounds == CGRect(x: 61, y: 288, width: 1160, height: 745),
            "left,top,right,bottom should become a rect: \(String(describing: hit?.bounds))")
        #expect(FinderWatcher.parse("NONE") == nil, "no Finder window is no folder")
        #expect(FinderWatcher.parse("/a|1,2,3") == nil, "a short reply is no folder")

        let folder = CGRect(x: 61, y: 288, width: 1160, height: 745)
        #expect(FinderWatcher.near(folder, folder.offsetBy(dx: 1, dy: 0)), "rounding slack")
        #expect(!FinderWatcher.near(folder, folder.offsetBy(dx: 40, dy: 0)), "another window is not it")
    }

    /// A script that doesn't compile fails every poll without a word, and Finder's notes never
    /// show. Compiling sends Finder nothing.
    @Test func scriptCompiles() {
        var error: NSDictionary?
        let compiled = FinderWatcher.script?.compileAndReturnError(&error) == true
        #expect(compiled, "the Finder script must compile: \(error ?? [:])")
    }
}
