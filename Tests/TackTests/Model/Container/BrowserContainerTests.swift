import Testing
@testable import swift_executable

@MainActor
struct BrowserContainerTests {
    @Test func urlNormalization() {
        // Query and fragment are session noise; a note pinned to a page should survive them.
        #expect(
            BrowserContainer.normalize("https://github.com/x/y?tab=readme#install") == "https://github.com/x/y",
            "should strip query and fragment")
        #expect(
            BrowserContainer.normalize("https://x.com/a") == "https://x.com/a",
            "a clean URL should pass through untouched")

        // Anything unparseable is used as-is rather than crashing or collapsing to "".
        #expect(BrowserContainer.normalize("notaurl") == "notaurl", "garbage should pass through")
        #expect(BrowserContainer.normalize("") == "", "empty should pass through")
    }
}
