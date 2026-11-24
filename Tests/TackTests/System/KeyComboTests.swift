import AppKit
import Carbon
import Testing
@testable import swift_executable

@MainActor
struct KeyComboTests {
    @Test func rules() {
        #expect(KeyCombo(keyCode: 45, flags: [.shift], key: "n") == nil, "⇧ alone is not enough")
        let n = KeyCombo(keyCode: 45, flags: [.control, .option, .capsLock, .numericPad], key: "N")!
        #expect(n.flags == [.control, .option] && n.key == "n", "only ⌘⌃⌥⇧ survive, key lowercased")
        #expect(KeyCombo(keyCode: 45, flags: [.command, .shift, .option, .control], key: "n")!.display == "⌃⌥⇧⌘N")
        #expect(KeyCombo(keyCode: 49, flags: [.control], key: " ")!.display == "⌃Space")
        let f5 = String(UnicodeScalar(UInt16(NSF5FunctionKey))!)
        #expect(KeyCombo(keyCode: 96, flags: [.command], key: f5)!.display == "⌘F5")
        #expect(n.carbonModifiers == UInt32(controlKey | optionKey))
        #expect(KeyCombo(plist: n.plist) == n, "plist round trip")
    }

    /// Shaped like CopySymbolicHotKeys' entries; arrows carry the fn bit 0x20000.
    @Test func collidesWithSystemShortcuts() {
        let n = KeyCombo(keyCode: 45, flags: [.control, .option], key: "n")!
        let shot = KeyCombo(keyCode: 20, flags: [.command, .shift], key: "3")!
        let up = KeyCombo(keyCode: 126, flags: [.control], key: String(UnicodeScalar(UInt16(NSUpArrowFunctionKey))!))!
        let system: [[String: Any]] = [
            ["kHISymbolicHotKeyCode": 20, "kHISymbolicHotKeyModifiers": 768, "kHISymbolicHotKeyEnabled": true],
            ["kHISymbolicHotKeyCode": 126, "kHISymbolicHotKeyModifiers": 135168, "kHISymbolicHotKeyEnabled": true],
            ["kHISymbolicHotKeyCode": 45, "kHISymbolicHotKeyModifiers": 6144, "kHISymbolicHotKeyEnabled": false],
        ]
        #expect(shot.collides(with: system), "⌘⇧3 is macOS's")
        #expect(up.collides(with: system), "the fn bit is ignored")
        #expect(!n.collides(with: system), "a disabled macOS shortcut doesn't count")
    }

    /// Built from real key presses, not hand-picked characters: non-character keys report raw
    /// layout codes through `characters(byApplyingModifiers:)`, every F-key the same one.
    @Test func fromRealEvents() {
        func combo(_ code: CGKeyCode) -> KeyCombo? {
            let cg = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
            cg.flags = [.maskControl, .maskAlternate]
            return NSEvent(cgEvent: cg).flatMap(KeyCombo.init(event:))
        }
        #expect(combo(96)?.display == "⌃⌥F5", "F5")
        #expect(combo(80)?.display == "⌃⌥F19", "F19")
        #expect(combo(126)?.display == "⌃⌥↑", "an arrow")
        #expect(combo(51)?.display == "⌃⌥⌫", "delete")
        #expect(combo(117)?.display == "⌃⌥⌦", "forward delete is not ⌫")
    }
}
