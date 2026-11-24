import AppKit

/// Everything the app puts in a menu: the status-bar menu and the invisible
/// Edit menu. No tracking state lives here — the stored properties it touches
/// stay on `AppDelegate`.
extension AppDelegate {
    /// The status-bar item. Retained by the caller; the bar only keeps a weak hold.
    func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = MenuBarIcon.image()

        let menu = NSMenu()
        let add = makeItem(HotKeyAction.addNote.title, #selector(addNote), symbol: "note.text", key: "")
        add.representedObject = HotKeyAction.addNote  // menuNeedsUpdate gives it its shortcut
        menu.addItem(add)
        menu.addItem(.separator())
        let open = makeItem(HotKeyAction.openTack.title, #selector(openTack), symbol: "macwindow", key: "")
        open.representedObject = HotKeyAction.openTack
        menu.addItem(open)
        menu.addItem(.separator())
        menu.addItem(
            makeItem("Check for Updates…", #selector(checkForUpdates), symbol: "arrow.down.circle", key: ""))
        menu.addItem(makeItem("Quit Tack", #selector(quit), symbol: "power", key: "q"))
        menu.items.forEach { $0.target = self }
        menu.delegate = self
        item.menu = menu
        return item
    }

    /// Creates a status-bar menu item with its action, keyboard shortcut, and SF Symbol.
    private func makeItem(_ title: String, _ action: Selector, symbol: String, key: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        img?.isTemplate = true  // menus recolour template images to match highlight/light-dark
        i.image = img
        return i
    }

    /// Shows the current container's note, or creates a centred note titled "New note" when none
    /// is saved — the title selected, so typing replaces it.
    @objc func addNote() {
        guard let container = resolve(), let f = container.frame() else { return }
        // The dashboard grows out of a note's own window: showing a note in it would shrink it back
        // and send the typing into a card nobody can see.
        if let host = dashboardNote, notes[container.app]?.window === host { return NSSound.beep() }
        let hit: (note: Note, level: Int)?
        do {
            hit = try container.load()
        } catch {
            reportPersistenceError(error)
            return
        }
        let start = Coord.center(note: NotePreferences.shared.defaultSize, window: f.bounds.size)
        showNote(
            hit?.note ?? Note(text: "# New note", dx: start.dx, dy: start.dy), frame: f, container: container,
            level: hit?.level ?? container.finestLevel)  // finest available, promote later
        current = container
        NSApp.activate(ignoringOtherApps: true)
        notes[container.app]?.window.focusForEditing(selectingText: hit == nil)
    }

    /// Opens the Tack window on every note. The floating notes are flushed first: each can be up
    /// to a debounce behind the disk the grid is about to read.
    @objc func openTack() { openDashboard(from: nil) }

    @objc func checkForUpdates() { updater.check(quietly: false) }

    /// Terminates Tack through AppKit, which first asks the app delegate to flush pending saves.
    @objc func quit() { NSApp.terminate(nil) }
}

extension AppDelegate: NSMenuDelegate {
    /// Every time the menu opens: Settings can change a shortcut at any moment.
    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items {
            guard let action = item.representedObject as? HotKeyAction else { continue }
            let combo = NotePreferences.shared.hotKey(action)
            item.keyEquivalent = combo?.key ?? ""
            item.keyEquivalentModifierMask = combo?.flags ?? []
        }
    }
}
