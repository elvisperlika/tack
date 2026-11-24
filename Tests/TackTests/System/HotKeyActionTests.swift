import Testing
@testable import swift_executable

@MainActor
struct HotKeyActionTests {
    @Test func defaultCombos() {
        #expect(HotKeyAction.addNote.defaultCombo.display == "⌃⌥N")
        #expect(HotKeyAction.openTack.defaultCombo.display == "⌃⌥H")
    }
}
