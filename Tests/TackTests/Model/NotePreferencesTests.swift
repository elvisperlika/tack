import Foundation
import Testing
@testable import swift_executable

@MainActor
struct NotePreferencesTests {
    private let store = IsolatedDefaults()
    private var defaults: UserDefaults { store.defaults }

    @Test func paletteAddsOnceAndRemoves() {
        let prefs = NotePreferences(defaults: defaults)
        let base = prefs.palette
        prefs.addColor("123456")
        #expect(prefs.palette == base + ["123456"], "addColor should append")
        prefs.addColor("123456")
        #expect(prefs.palette == base + ["123456"], "addColor should dedupe")
        prefs.removeColor("123456")
        #expect(prefs.palette == base, "removeColor should drop the colour")
    }

    /// Never empty the palette: removing the last colour is a no-op.
    @Test func paletteKeepsOneColour() {
        let prefs = NotePreferences(defaults: defaults)
        var only = prefs.palette
        while only.count > 1 { prefs.removeColor(only[0]); only = prefs.palette }
        let last = only[0]
        prefs.removeColor(last)
        #expect(prefs.palette == [last], "palette must keep at least one colour")
    }

    /// A swatch's label: the presets have names, a colour the user added has only its code.
    @Test func colourNames() {
        #expect(NotePreferences.name(ofColor: "FFEB73") == "Yellow")
        #expect(NotePreferences.name(ofColor: "aec6ff") == "Blue", "case doesn't matter")
        #expect(NotePreferences.name(ofColor: "123456") == "#123456")
    }

    @Test func hotKeysPersist() {
        let prefs = NotePreferences(defaults: defaults)
        #expect(prefs.hotKey(.addNote) == HotKeyAction.addNote.defaultCombo, "unset means the default")
        let x = KeyCombo(keyCode: 7, flags: [.command, .option], key: "x")!
        prefs.setHotKey(x, for: .addNote)
        #expect(NotePreferences(defaults: defaults).hotKey(.addNote) == x, "a recorded combo persists")
        prefs.setHotKey(nil, for: .addNote)
        #expect(prefs.hotKey(.addNote) == nil, "disabled stays disabled, not back to the default")
        #expect(prefs.hotKey(.openTack) == HotKeyAction.openTack.defaultCombo, "actions are independent")
        defaults.set("garbage", forKey: "hotKey.openTack")
        #expect(prefs.hotKey(.openTack) == HotKeyAction.openTack.defaultCombo, "an unreadable value falls back")
    }

    @Test func lastOpenedVersionPersists() {
        let prefs = NotePreferences(defaults: defaults)
        #expect(prefs.lastOpenedVersion == nil, "unset at first")
        prefs.lastOpenedVersion = "1.11.0"
        #expect(NotePreferences(defaults: defaults).lastOpenedVersion == "1.11.0", "the last opened version persists")
    }
}
