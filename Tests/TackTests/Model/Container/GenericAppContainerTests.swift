import Testing
@testable import swift_executable

@MainActor
struct GenericAppContainerTests {
    @Test func identityFallsBackToTitle() {
        let id = GenericAppContainer.identity
        #expect(id("file:///a.pdf", "a.pdf") == "file:///a.pdf", "a document wins over the title")
        #expect(id(nil, "Settings") == "Settings", "no document → the title")
        // Electron apps such as Notion report an empty AXDocument instead of none.
        #expect(id("", "My page") == "My page", "an empty document must fall back to the title")
        #expect(id("", "") == nil && id(nil, nil) == nil, "nothing to name the window by → no container")
    }
}
