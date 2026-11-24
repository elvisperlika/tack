import AppKit
import Testing
@testable import swift_executable

@MainActor
struct LevelNameTests {
    @Test func labels() {
        // 3-part path (a browser tab): app / window / tab
        #expect(LevelName.label(level: 0, of: 3) == "Pin to this app", "level 0 is always the app")
        #expect(LevelName.label(level: 1, of: 3) == "Pin to this window", "middle is the window")
        #expect(LevelName.label(level: 2, of: 3) == "Pin to this tab", "deepest of 3 is the tab")

        // 2-part path (a plain app window, or Preview where AXDocument already names the tab):
        // the deepest level is the window itself, not a tab.
        #expect(LevelName.label(level: 0, of: 2) == "Pin to this app", "level 0 is always the app")
        #expect(LevelName.label(level: 1, of: 2) == "Pin to this window", "deepest of 2 is a window")
    }

    /// The pill's picker wears one symbol per level: distinct, and real on this macOS.
    @Test func symbols() {
        let symbols = (0...2).map { LevelName.symbol(level: $0, of: 3) }
        #expect(Set(symbols).count == 3, "app, window and tab need three different symbols")
        #expect(LevelName.symbol(level: 1, of: 2) == symbols[1], "a 2-part path ends at a window")
        for name in symbols {
            let found = NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
            #expect(found, "\(name) is not an SF Symbol here — its dot would be blank")
        }
    }
}
