import Testing
@testable import swift_executable

@MainActor
struct AXWindowsTests {
    /// The browser lookup: a search records the way to its hit, and that way is reusable.
    @Test func treePathIsRemembered() {
        // Each node is its own list of children; the leaf "web" is the target.
        indirect enum Tree { case node(String, [Tree]) }
        let kids: (Tree) -> [Tree] = { if case .node(_, let k) = $0 { return k } else { return [] } }
        let isWeb: (Tree) -> Bool = { if case .node("web", _) = $0 { return true } else { return false } }
        let tree = Tree.node("win", [
            .node("toolbar", [.node("button", [])]),
            .node("group", [.node("tabs", []), .node("web", [])]),
        ])
        var path: [Int] = []
        let hit = AXWindows.find(from: tree, path: &path, children: kids, match: isWeb)
        #expect(hit != nil && path == [1, 1], "the search should record the way to its hit: \(path)")
        #expect(
            AXWindows.follow(path, from: tree, children: kids, match: isWeb) != nil,
            "a remembered path should lead back to the web area")
        #expect(
            AXWindows.follow([0, 0], from: tree, children: kids, match: isWeb) == nil,
            "a path that lands on something else is a miss")
        #expect(
            AXWindows.follow([1, 5], from: tree, children: kids, match: isWeb) == nil,
            "a path past the end of a level is a miss, not a crash")
    }
}
