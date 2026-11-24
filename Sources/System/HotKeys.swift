import AppKit
import Carbon

/// What a global shortcut can do. The raw value names its stored combination, so it is a
/// compatibility promise once shipped.
enum HotKeyAction: String, CaseIterable {
    case addNote, openTack

    var title: String {
        switch self {
        case .addNote: "Add note here"
        case .openTack: "Open Tack"
        }
    }

    /// shortcut: defaults are QWERTY key positions; on Dvorak the label and the key disagree until the user re-records.
    var defaultCombo: KeyCombo {
        switch self {
        case .addNote: KeyCombo(keyCode: UInt16(kVK_ANSI_N), flags: [.control, .option], key: "n")!
        case .openTack: KeyCombo(keyCode: UInt16(kVK_ANSI_H), flags: [.control, .option], key: "h")!
        }
    }
}

/// A key and the modifiers held with it. `keyCode` is the physical key, what Carbon registers;
/// `key` is the character it typed when recorded, what the menu shows as its key equivalent.
struct KeyCombo: Equatable {
    let keyCode: UInt16
    let flags: NSEvent.ModifierFlags
    let key: String

    /// Nil without ⌘, ⌃ or ⌥: ⇧ alone would steal capitals from every app. Caps Lock, fn and the
    /// keypad bit are dropped, so a combination matches however it happens to be typed.
    init?(keyCode: UInt16, flags: NSEvent.ModifierFlags, key: String) {
        let flags = flags.intersection([.command, .control, .option, .shift])
        guard !flags.isDisjoint(with: [.command, .control, .option]) else { return nil }
        self.keyCode = keyCode
        self.flags = flags
        self.key = key.lowercased()
    }

    /// The key as typed with no modifier at all: `charactersIgnoringModifiers` still applies ⇧,
    /// which would turn ⇧⌘3 into ⇧⌘#. Only a printable one, though: for F-keys, arrows and the
    /// deletes it gives the layout's raw control codes (every F-key the same), and for a dead key
    /// nothing, where `charactersIgnoringModifiers` has the function-key character AppKit expects.
    init?(event: NSEvent) {
        let plain = event.characters(byApplyingModifiers: []).flatMap {
            $0.isEmpty || $0.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) ? nil : $0
        }
        self.init(keyCode: event.keyCode, flags: event.modifierFlags, key: plain ?? event.charactersIgnoringModifiers ?? "")
    }

    /// "⌃⌥⇧⌘N": the modifiers in the order macOS menus draw them, then the key.
    var display: String {
        let glyphs: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return glyphs.filter { flags.contains($0.0) }.map(\.1).joined() + label
    }

    /// The key as a person names it: function keys spelled out, the invisible ones drawn.
    private var label: String {
        guard let scalar = key.unicodeScalars.first else { return "" }
        let c = Int(scalar.value)
        if (NSF1FunctionKey...NSF20FunctionKey).contains(c) { return "F\(c - NSF1FunctionKey + 1)" }
        let named: [Int: String] = [
            32: "Space", 13: "↩", 9: "⇥", 127: "⌫", NSDeleteFunctionKey: "⌦",
            NSLeftArrowFunctionKey: "←", NSRightArrowFunctionKey: "→",
            NSUpArrowFunctionKey: "↑", NSDownArrowFunctionKey: "↓",
        ]
        return named[c] ?? key.uppercased()
    }

    var carbonModifiers: UInt32 {
        let pairs: [(NSEvent.ModifierFlags, Int)] = [
            (.command, cmdKey), (.option, optionKey), (.control, controlKey), (.shift, shiftKey),
        ]
        return UInt32(pairs.filter { flags.contains($0.0) }.reduce(0) { $0 | $1.1 })
    }

    var plist: [String: Any] { ["keyCode": Int(keyCode), "flags": Int(flags.rawValue), "key": key] }

    init?(plist: [String: Any]) {
        guard let code = (plist["keyCode"] as? Int).flatMap(UInt16.init(exactly:)),
            let raw = (plist["flags"] as? Int).flatMap(UInt.init(exactly:)),
            let key = plist["key"] as? String
        else { return nil }
        self.init(keyCode: code, flags: NSEvent.ModifierFlags(rawValue: raw), key: key)
    }

    /// Whether an enabled macOS shortcut (Spotlight, screenshots, Mission Control…) already has
    /// this combination. Entries carry extra bits, the arrows' fn among them, so only ⌘⌃⌥⇧ count.
    func collides(with system: [[String: Any]]) -> Bool {
        let mask = cmdKey | optionKey | controlKey | shiftKey
        return system.contains {
            ($0[kHISymbolicHotKeyEnabled] as? Bool) == true
                && ($0[kHISymbolicHotKeyCode] as? Int) == Int(keyCode)
                && ($0[kHISymbolicHotKeyModifiers] as? Int ?? 0) & mask == Int(carbonModifiers)
        }
    }

    /// macOS's own shortcuts, enabled or not. Another app's global shortcut is not in here, and
    /// nothing else lists it: `RegisterEventHotKey` succeeds even for a combination it holds.
    static func systemShortcuts() -> [[String: Any]] {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr else { return [] }
        return list?.takeRetainedValue() as? [[String: Any]] ?? []
    }
}

/// System-wide shortcuts through Carbon: the one API that takes a key away from the app in front
/// without asking for a permission, and fires without bringing Tack forward. One instance lives
/// as long as the app, because the event handler holds it unretained.
final class HotKeys {
    var onPress: ((HotKeyAction) -> Void)?
    private var refs: [HotKeyAction: EventHotKeyRef] = [:]
    private static let signature: OSType = 0x5441_434B  // "TACK"

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // A C callback can't capture, so `self` travels as the handler's user data.
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                var id = EventHotKeyID()
                guard let event, let userData,
                    GetEventParameter(
                        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                        MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                    id.signature == HotKeys.signature, HotKeyAction.allCases.indices.contains(Int(id.id))
                else { return OSStatus(eventNotHandledErr) }
                Unmanaged<HotKeys>.fromOpaque(userData).takeUnretainedValue().onPress?(HotKeyAction.allCases[Int(id.id)])
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Replaces `action`'s shortcut with `combo`; nil only turns it off. False when Carbon refuses,
    /// which it does only for a combination this app already holds.
    @discardableResult
    func register(_ combo: KeyCombo?, for action: HotKeyAction) -> Bool {
        if let old = refs.removeValue(forKey: action) { UnregisterEventHotKey(old) }
        guard let combo, let index = HotKeyAction.allCases.firstIndex(of: action) else { return true }
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(combo.keyCode), combo.carbonModifiers, EventHotKeyID(signature: Self.signature, id: UInt32(index)),
            GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        refs[action] = ref
        return true
    }
}
