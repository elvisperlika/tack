import AppKit

/// The dashboard's settings page: the global shortcuts, then which Tack this is and where it
/// comes from.
final class SettingsView: NSView {
    /// "★ 12 stars" under the link. Empty until GitHub answers, and left empty if it doesn't:
    /// a page that can't reach the network just doesn't mention stars.
    private let stars = NSTextField(labelWithString: "")
    private let link: NSButton
    private let hotKeys: HotKeys
    /// Registers every stored shortcut and returns the ones refused: the app owns that, not the page.
    private let register: () -> [HotKeyAction]
    private let prefs = NotePreferences.shared
    private var recorders: [HotKeyAction: ShortcutRecorder] = [:]
    private var warnings: [HotKeyAction: NSTextField] = [:]

    init(hotKeys: HotKeys, register: @escaping () -> [HotKeyAction]) {
        self.hotKeys = hotKeys
        self.register = register
        link = NSButton(title: "github.com/\(Updater.repo)", target: nil, action: nil)
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        autoresizingMask = [.width, .height]

        let icon = NSImageView(image: NSApp.applicationIconImage ?? NSImage())
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true

        let name = NSTextField(labelWithString: "Tack")
        name.font = .systemFont(ofSize: 20, weight: .semibold)
        name.textColor = .labelColor

        let version = NSTextField(labelWithString: "Version \(Updater.installedVersion)")
        version.font = .systemFont(ofSize: 12)
        version.textColor = .secondaryLabelColor
        version.isSelectable = true  // so a bug report can paste it

        link.target = self
        link.action = #selector(openGitHub)
        link.isBordered = false
        link.contentTintColor = .linkColor
        link.font = .systemFont(ofSize: 12)
        link.setAccessibilityLabel("Open Tack on GitHub")

        stars.font = .systemFont(ofSize: 12)
        stars.textColor = .secondaryLabelColor

        let column = NSStackView(views: [icon, name, version, link, stars])
        column.orientation = .vertical
        column.alignment = .centerX
        column.spacing = 6
        column.setCustomSpacing(12, after: icon)
        column.setCustomSpacing(12, after: version)

        let page = NSStackView(views: [shortcutsSection(), column])
        page.orientation = .vertical
        page.alignment = .centerX
        page.spacing = 40
        page.translatesAutoresizingMaskIntoConstraints = false
        addSubview(page)
        NSLayoutConstraint.activate([
            page.centerXAnchor.constraint(equalTo: centerXAnchor),
            page.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    /// One row per action: its name, the recorder, and under it why the shortcut won't work, if
    /// that can be known.
    private func shortcutsSection() -> NSView {
        let header = NSTextField(labelWithString: "Shortcuts")
        header.font = .systemFont(ofSize: 13, weight: .semibold)
        var views: [NSView] = [header]
        for action in HotKeyAction.allCases {
            let title = NSTextField(labelWithString: action.title)
            title.font = .systemFont(ofSize: 12)
            title.alignment = .right
            title.widthAnchor.constraint(equalToConstant: 100).isActive = true
            let recorder = ShortcutRecorder(title: action.title)
            recorder.onBegin = { [weak self] in self?.suspend() }
            recorder.onCancel = { [weak self] in self?.resume() }
            recorder.onRecord = { [weak self] in self?.record($0, for: action) }
            recorders[action] = recorder
            let warning = NSTextField(labelWithString: "")
            warning.font = .systemFont(ofSize: 11)
            warning.textColor = .systemOrange
            warning.isHidden = true
            warnings[action] = warning
            views += [NSStackView(views: [title, recorder]), warning]
        }
        let section = NSStackView(views: views)
        section.orientation = .vertical
        section.alignment = .centerX
        section.spacing = 6
        section.setCustomSpacing(10, after: header)
        return section
    }

    /// Both, not just the one being recorded: pressing the other action's shortcut has to reach
    /// the recorder, to be told it is taken, instead of firing.
    private func suspend() { HotKeyAction.allCases.forEach { hotKeys.register(nil, for: $0) } }

    /// Puts every shortcut back and says, under each row, why one of them won't work.
    private func resume() {
        let refused = register()
        let system = KeyCombo.systemShortcuts()
        for action in HotKeyAction.allCases {
            let combo = prefs.hotKey(action)
            recorders[action]?.combo = combo
            guard let combo else {
                warn(action, nil)
                continue
            }
            if refused.contains(action) {
                warn(action, "\(combo.display) couldn't be turned on")
            } else if combo.collides(with: system) {
                warn(action, "\(combo.display) is already used by macOS")  // kept: the user may turn macOS's off
            } else {
                warn(action, nil)
            }
        }
    }

    private func record(_ combo: KeyCombo?, for action: HotKeyAction) {
        if let combo, let taken = HotKeyAction.allCases.first(where: { $0 != action && prefs.hotKey($0) == combo }) {
            resume()
            warn(action, "\(combo.display) is already used by \(taken.title)")
            return
        }
        prefs.setHotKey(combo, for: action)
        resume()
    }

    private func warn(_ action: HotKeyAction, _ message: String?) {
        warnings[action]?.stringValue = message ?? ""
        warnings[action]?.isHidden = message == nil
    }

    required init?(coder: NSCoder) { fatalError("not from a nib") }

    /// Every time the page goes up, so the count is fresh rather than from the first visit.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        resume()  // fresh from preferences, with whatever macOS has taken since
        Task { @MainActor [weak self] in
            guard let count = try? await Updater.stars() else { return }
            let line = NSMutableAttributedString(
                string: "★", attributes: [.foregroundColor: NSColor.systemYellow])
            line.append(NSAttributedString(
                string: " \(count) \(count == 1 ? "star" : "stars")",
                attributes: [.foregroundColor: NSColor.secondaryLabelColor]))
            line.addAttribute(.font, value: NSFont.systemFont(ofSize: 12), range: NSRange(location: 0, length: line.length))
            self?.stars.attributedStringValue = line
        }
    }

    // The cursor says it's a link, like the text says.
    override func resetCursorRects() {
        addCursorRect(convert(link.bounds, from: link), cursor: .pointingHand)
    }

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/\(Updater.repo)") { NSWorkspace.shared.open(url) }
    }
}
