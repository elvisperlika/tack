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
    private var monitor: Any?

    init(title: String) {
        super.init(frame: .zero)
        field.target = self
        field.action = #selector(start)
        field.bezelStyle = .push
        field.setAccessibilityLabel(title)
        field.widthAnchor.constraint(equalToConstant: 150).isActive = true

        clear.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Turn off \(title)")
        clear.isBordered = false
        clear.contentTintColor = .tertiaryLabelColor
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

    @objc func start() {
        guard !listening else { return }
        listening = true
        guard window?.makeFirstResponder(self) == true else {
            listening = false
            return
        }
        // Keys and clicks are seen before AppKit dispatches them: ⌘Q must be recorded instead of
        // reaching the Edit menu, and a click anywhere but the field ends the recording.
        // Not `self?.handle(event) ?? event`: that would hand back the very events `handle` swallows.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) {
            [weak self] event in
            guard let self else { return event }
            return handle(event)
        }
        onBegin?()
    }

    /// What the monitor does with an event while listening. Nil swallows it.
    func handle(_ event: NSEvent) -> NSEvent? {
        guard listening else { return event }
        guard event.type == .keyDown else {
            let onField = event.windowNumber == window?.windowNumber && bounds.contains(convert(event.locationInWindow, from: nil))
            if !onField { cancel() }
            return event
        }
        if event.keyCode == UInt16(kVK_Escape) {
            cancel()
        } else if let combo = KeyCombo(event: event) {
            stop()
            onRecord?(combo)
        } else {
            NSSound.beep()  // needs ⌘, ⌃ or ⌥
        }
        return nil
    }

    private func stop() {
        listening = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    @objc private func turnOff() {
        cancel()
        onRecord?(nil)
    }

    @objc private func cancel() {
        guard listening else { return }
        stop()
        onCancel?()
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
