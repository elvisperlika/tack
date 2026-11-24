import AppKit
import Carbon

/// The field Settings records a global shortcut with: click it, press a combination, done.
/// Esc gives up, ✕ turns the shortcut off. It only reports; Settings decides what to keep.
final class ShortcutRecorder: NSView {
    var combo: KeyCombo? { didSet { refresh() } }
    /// Listening started: the shortcuts must stop firing, or pressing one would act instead of record.
    var onBegin: (() -> Void)?
    /// A new combination, or nil from ✕.
    var onRecord: ((KeyCombo?) -> Void)?
    /// Esc, a click elsewhere, the window losing focus or the page going away.
    var onCancel: (() -> Void)?

    private let field = NSButton(title: "", target: nil, action: nil)
    private let clear = NSButton()
    private var listening = false { didSet { refresh() } }

    init(title: String) {
        super.init(frame: .zero)
        field.target = self
        field.action = #selector(start)
        field.bezelStyle = .push
        field.refusesFirstResponder = true  // a click must leave the keys with the recorder
        field.setAccessibilityLabel(title)
        field.widthAnchor.constraint(equalToConstant: 150).isActive = true

        clear.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Turn off \(title)")
        clear.isBordered = false
        clear.contentTintColor = .tertiaryLabelColor
        clear.refusesFirstResponder = true
        clear.target = self
        clear.action = #selector(turnOff)

        let row = NSStackView(views: [field, clear])
        row.spacing = 4
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override var acceptsFirstResponder: Bool { listening }

    @objc private func start() {
        listening = true
        guard window?.makeFirstResponder(self) == true else {
            listening = false
            return
        }
        onBegin?()
    }

    @objc private func turnOff() {
        cancel()
        onRecord?(nil)
    }

    @objc private func cancel() {
        guard listening else { return }
        listening = false
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        guard listening else { return super.keyDown(with: event) }
        if event.keyCode == UInt16(kVK_Escape) { return cancel() }
        guard let combo = KeyCombo(event: event) else { return NSSound.beep() }  // needs ⌘, ⌃ or ⌥
        listening = false
        onRecord?(combo)
    }

    /// ⌘ combinations come here before keyDown and would otherwise reach the Edit menu: ⌘Q
    /// would quit Tack instead of being recorded.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard listening, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        keyDown(with: event)
        return true
    }

    override func resignFirstResponder() -> Bool {
        cancel()
        return super.resignFirstResponder()
    }

    /// Whatever ends the recording, the shortcuts must come back: the page going away doesn't
    /// resign the first responder, and another app taking focus doesn't either.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        cancel()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        if let newWindow {
            NotificationCenter.default.addObserver(
                self, selector: #selector(cancel), name: NSWindow.didResignKeyNotification, object: newWindow)
        }
    }

    private func refresh() {
        field.title = listening ? "Press keys…" : combo?.display ?? "Record Shortcut"
        clear.isHidden = combo == nil || listening
    }
}
