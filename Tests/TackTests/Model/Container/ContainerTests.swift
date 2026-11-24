import Foundation
import Testing
@testable import swift_executable

@MainActor
struct ContainerTests {
    @Test func keys() {
        let p = ["com.foo.Bar", "doc.txt"]
        #expect(Container.key(path: p, level: 0) == "com.foo.Bar", "app level should be the bundle ID")

        // The no-migration guarantee: identical to the `bundle + "|" + ident` key the app wrote
        // before Container existed. If this fails, every existing app note is orphaned.
        #expect(Container.key(path: p, level: 1) == "com.foo.Bar|doc.txt", "key format changed")

        #expect(Container.key(path: ["a", "b", "c"], level: 1) == "a|b", "should join a prefix only")
        #expect(Container.key(path: ["a", "b", "c"], level: 2) == "a|b|c", "finest should join all")

        let stable = FakeContainer(path: ["app", "old title", "tab-id"], finestKey: "app|tab-id")
        #expect(stable.key(at: 0) == "app", "stable tab key must not change coarser levels")
        #expect(stable.key(at: 1) == "app|old title", "window level should retain its own identity")
        #expect(stable.key(at: 2) == "app|tab-id", "tab key must exclude the mutable title")
        #expect(stable.focusKey == "app|tab-id", "focus identity should use the stable tab key")
        let renamed = FakeContainer(path: ["app", "new title", "tab-id"], finestKey: "app|tab-id")
        #expect(renamed.focusKey == stable.focusKey, "a title change must not change tab identity")
    }

    /// Belt and braces alongside keys(): the generic container's finest key must be exactly
    /// what AXWindows.focused built before Container existed.
    @Test func genericKeyMatchesLegacyFormat() {
        let legacy = "com.foo.Bar" + "|" + "Untitled 1"
        #expect(
            Container.key(path: ["com.foo.Bar", "Untitled 1"], level: 1) == legacy,
            "generic key drifted from the legacy format — existing notes would orphan")
    }

    @Test func loadFallsBackToCoarserLevels() throws {
        let c = FakeContainer(path: ["app", "win", "tab"])
        let n = Note(text: "hi", dx: 1, dy: 2)
        #expect(try c.load() == nil, "no note anywhere should not resolve")

        try c.write(n, at: 1)  // a window-level note
        let hit = try #require(try c.load(), "a window note should be visible from the tab")
        #expect(hit.note == n && hit.level == 1, "should fall back to the window level: \(hit)")

        try c.write(Note(text: "tab", dx: 3, dy: 4), at: 2)
        #expect(try c.load()?.level == 2, "the finest note wins when both exist")
    }

    @Test func promotion() throws {
        let c = FakeContainer(path: ["app", "win", "tab"])
        let n = Note(text: "hi", dx: 1, dy: 2)
        try c.write(n, at: 2)

        try c.move(n, from: 2, to: 1)
        #expect(try c.note(at: 2) == nil, "the old key should be gone after promotion")
        #expect(try c.note(at: 1) == n, "the note should live at the window level now")
        #expect(try c.load()?.level == 1, "and lookup should find it there")
        #expect(c.pinLevels == [0, 1, 2], "a plain surface offers every level")
        let tabbed = FakeContainer(path: ["app", "title", "url"], finestKey: "app|url")
        #expect(tabbed.pinLevels == [0, 2], "a title-keyed window is not a place to pin")

        let other = Note(text: "other", dx: 0, dy: 0)
        try c.write(other, at: 0)
        #expect(throws: (any Error).self, "moving onto an occupied level must throw") {
            try c.move(n, from: 1, to: 0)
        }
        let kept = try c.note(at: 0)
        let unmoved = try c.note(at: 1)
        #expect(kept == other && unmoved == n, "a refused move must leave both notes as they were")
    }

    @Test func failedMoveNeverLosesTheNote() throws {
        let c = FakeContainer(path: ["app", "win", "tab"])
        let n = Note(text: "safe", dx: 1, dy: 2)
        try c.write(n, at: 2)
        c.writes = []
        c.failingLevel = 1

        #expect(throws: (any Error).self, "a failed destination write must throw") {
            try c.move(n, from: 2, to: 1)
        }
        #expect(c.writes == [1], "destination must be attempted before source deletion")
        #expect(try c.note(at: 2) == n, "a failed destination write must preserve the source")

        c.writes = []
        c.failingLevel = 2
        #expect(throws: (any Error).self, "a failed source deletion must throw") {
            try c.move(n, from: 2, to: 1)
        }
        #expect(c.writes == [1, 2], "move must write destination, then delete source")
        let duplicatedSource = try c.note(at: 2)
        let destination = try c.note(at: 1)
        #expect(duplicatedSource == n && destination == n, "failure may duplicate, never lose the note")
    }

    /// Finder is the one app guaranteed installed, so it's the only name worth checking.
    @Test func appNames() {
        let ghost = "com.example.not-installed"
        #expect(Container.appName(bundleID: FinderContainer.bundleID) == "Finder", "installed apps get their name")
        #expect(Container.appName(bundleID: ghost) == ghost, "an uninstalled app falls back to its bundle ID")
    }

    @Test func labels() {
        let ghost = "com.example.not-installed"
        #expect(Container.label(for: ghost + "|Draft") == ghost + " — Draft", "a window title reads as-is")
        #expect(
            Container.label(for: FinderContainer.bundleID + "|/Users/me/Projects") == "Finder — Projects",
            "a folder reads as its own name")
        #expect(
            Container.label(for: "com.apple.Terminal|/dev/ttys003") == "Terminal — ttys003",
            "a tty reads as the tab it is")
        #expect(
            Container.label(for: ghost + "|https://example.com/page") == ghost + " — example.com/page",
            "a URL drops its scheme")
        #expect(
            Container.label(for: ghost + "|https://example.com/") == ghost + " — example.com",
            "a bare host drops its trailing slash")
        #expect(Container.label(for: ghost) == ghost, "an app-level key is just the app")
    }

    @Test func scopeNames() {
        let ghost = "com.example.not-installed"
        #expect(Container.scopeName(for: ghost) == "App", "one component is the whole app")
        #expect(Container.scopeName(for: FinderContainer.bundleID + "|/Users/me") == "Folder", "Finder pins to folders")
        #expect(Container.scopeName(for: "com.google.Chrome|https://example.com") == "Tab", "browsers pin to tabs")
        #expect(Container.scopeName(for: "com.apple.Terminal|/dev/ttys003") == "Tab", "terminals pin to tabs")
        #expect(Container.scopeName(for: ghost + "|Draft") == "Window", "everything else pins to windows")
    }

    @Test func revealTargets() {
        let ghost = "com.example.not-installed"
        #expect(
            Container.revealTarget(for: FinderContainer.bundleID + "|/Users/me") == .folder("/Users/me"),
            "a Finder note opens its folder")
        #expect(
            Container.revealTarget(for: "com.google.Chrome|title|https://example.com/page")
                == .url(URL(string: "https://example.com/page")!), "a tab note opens its page")
        let pdf = "file:///Users/me/My%20Paper%20(1).pdf"
        #expect(
            Container.revealTarget(for: "com.apple.Preview|" + pdf) == .url(URL(string: pdf)!),
            "a document note opens its document")
        #expect(
            Container.revealTarget(for: "com.mitchellh.ghostty|file:///Users/me/Projects/") == .app,
            "a terminal's working folder is not opened — that would spawn a window")
        #expect(
            Container.revealTarget(for: "com.apple.Terminal|/dev/ttys003") == .app,
            "a tty is a path, not a page — Terminal just comes forward")
        #expect(Container.revealTarget(for: ghost + "|Draft") == .app, "a window note just raises its app")
        #expect(Container.revealTarget(for: ghost) == .app, "an app note raises its app")
    }
}
