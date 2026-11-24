import AppKit
import Carbon
import Foundation

/// `swift run swift-executable --selftest` — the runnable checks for the non-trivial logic.
enum SelfTest {
    static func run() {
        noteStoreRoundTrip()
        corruptJSONIsPreserved()
        writeFailureIsReported()
        centralBackupKeepsPreviousVersion()
        appNotesRoundTrip()
        allAppNotes()
        noteKeyLabels()
        stableKeyMigration()
        coordFlip()
        fitToWindow()
        clampToWindow()
        containResize()
        centerNewNote()
        colorHexRoundTrip()
        containerKeys()
        containerLoadFallback()
        containerPromotion()
        containerMovePreservesSourceOnFailure()
        finderContainerRoundTrip()
        finderReplyParsing()
        appleScriptsCompile()
        windowPicking()
        rearrangingIsDetected()
        genericKeyMatchesLegacyFormat()
        genericIdentityFallsBackToTitle()
        levelLabels()
        debouncerCollapses()
        trackingBacksOff()
        markdownSpans()
        markdownParse()
        markdownListEditing()
        inlineToggleKeepsListMarkers()
        markdownRoundTrip()
        markdownInlineClosing()
        blockStyleAtCaret()
        blockNavigation()
        backspaceAtTheEnd()
        noteSizeIsOptional()
        urlNormalization()
        mergeKeepsNewerFile()
        emptyNoteSurvivesItsOwnSave()
        updateVersions()
        updateReleaseParsing()
        releaseNotesListing()
        releaseNotesOpenOnce()
        releaseCardCentring()
        treePathIsRemembered()
        notePreferencesPalette()
        keyComboRules()
        keyComboFromRealEvents()
        hotKeyPersistence()
        hotKeyRegistration()
        recorderEndsOnClickAway()
        fontFaces()
        pillGeometry()
        dotGlyphsAreCentred()
        print("✅ all self-tests passed")
    }

    static func allAppNotes() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("appnotes.json")

        assert(try! AppNotes.all(from: url).isEmpty, "no file yet is an empty list, not an error")
        try! AppNotes.save(key: "com.apple.Preview|Report.pdf", note: Note(text: "a", dx: 1, dy: 2), to: url)
        try! AppNotes.save(key: "com.apple.Terminal|/dev/ttys003", note: Note(text: "b", dx: 3, dy: 4), to: url)
        let all = try! AppNotes.all(from: url)
        assert(all.keys.sorted() == ["com.apple.Preview|Report.pdf", "com.apple.Terminal|/dev/ttys003"],
            "every stored key is listed")
        assert(all["com.apple.Preview|Report.pdf"]?.text == "a", "notes come back whole")

        try! AppNotes.save(key: "com.apple.Preview|Report.pdf", note: Note(text: "", dx: 1, dy: 2), to: url)
        assert(try! AppNotes.all(from: url).keys.sorted() == ["com.apple.Terminal|/dev/ttys003"],
            "a deleted note leaves the list")

        // The Finder half: a real folder with a note, and one that has gone since it was indexed.
        let folder = dir.appendingPathComponent("Documents")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try! NoteStore.save(folder: folder.path, note: Note(text: "finder", dx: 5, dy: 6))
        defer { NotePreferences.shared.forgetFolder(folder.path) }  // save() indexes the real domain
        let merged = StoredNote.list(
            appNotes: try! AppNotes.all(from: url),
            folders: [folder.path, dir.appendingPathComponent("gone").path])
        assert(merged.map(\.key) == [
            Container.key(path: [FinderContainer.bundleID, folder.path], level: 1),
            "com.apple.Terminal|/dev/ttys003",
        ], "both stores merge, sorted case-insensitively, and an unreachable folder drops out")
        assert(merged[0].folder == folder.path, "a Finder note knows the folder to write back to")
        assert(merged[1].folder == nil, "an app note has no folder")
        assert(merged[0].note.text == "finder" && merged[1].note.text == "b", "notes survive the merge")

        try! merged[0].save(Note(text: "", dx: 5, dy: 6))
        assert(try! NoteStore.load(folder: folder.path) == nil, "a StoredNote deletes through its own store")
    }

    static func noteKeyLabels() {
        // Finder is the one app guaranteed installed, so it's the only name worth asserting.
        assert(Container.appName(bundleID: FinderContainer.bundleID) == "Finder", "installed apps get their name")
        let ghost = "com.example.not-installed"
        assert(Container.appName(bundleID: ghost) == ghost, "an uninstalled app falls back to its bundle ID")
        assert(Container.label(for: ghost + "|Draft") == ghost + " — Draft", "a window title reads as-is")
        assert(Container.label(for: FinderContainer.bundleID + "|/Users/me/Projects") == "Finder — Projects",
            "a folder reads as its own name")
        assert(Container.label(for: "com.apple.Terminal|/dev/ttys003") == "Terminal — ttys003",
            "a tty reads as the tab it is")
        assert(Container.label(for: ghost + "|https://example.com/page") == ghost + " — example.com/page",
            "a URL drops its scheme")
        assert(Container.label(for: ghost + "|https://example.com/") == ghost + " — example.com",
            "a bare host drops its trailing slash")
        assert(Container.label(for: ghost) == ghost, "an app-level key is just the app")

        assert(Container.scopeName(for: ghost) == "App", "one component is the whole app")
        assert(Container.scopeName(for: FinderContainer.bundleID + "|/Users/me") == "Folder", "Finder pins to folders")
        assert(Container.scopeName(for: "com.google.Chrome|https://example.com") == "Tab", "browsers pin to tabs")
        assert(Container.scopeName(for: "com.apple.Terminal|/dev/ttys003") == "Tab", "terminals pin to tabs")
        assert(Container.scopeName(for: ghost + "|Draft") == "Window", "everything else pins to windows")

        assert(Container.revealTarget(for: FinderContainer.bundleID + "|/Users/me") == .folder("/Users/me"),
            "a Finder note opens its folder")
        assert(Container.revealTarget(for: "com.google.Chrome|title|https://example.com/page")
            == .url(URL(string: "https://example.com/page")!), "a tab note opens its page")
        let pdf = "file:///Users/me/My%20Paper%20(1).pdf"
        assert(Container.revealTarget(for: "com.apple.Preview|" + pdf) == .url(URL(string: pdf)!),
            "a document note opens its document")
        assert(Container.revealTarget(for: "com.mitchellh.ghostty|file:///Users/me/Projects/") == .app,
            "a terminal's working folder is not opened — that would spawn a window")
        assert(Container.revealTarget(for: "com.apple.Terminal|/dev/ttys003") == .app,
            "a tty is a path, not a page — Terminal just comes forward")
        assert(Container.revealTarget(for: ghost + "|Draft") == .app, "a window note just raises its app")
        assert(Container.revealTarget(for: ghost) == .app, "an app note raises its app")
    }

    static func releaseNotesListing() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for (name, text) in [
            ("1.9.0.md", "nine"), ("1.11.0.md", "eleven"), ("1.10.0.md", "ten"),
            ("next.md", "x"), ("README.md", "x"), ("notes.txt", "x"),
        ] {
            try! text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let all = ReleaseNotes.all(in: dir)
        assert(all.map(\.version) == ["1.11.0", "1.10.0", "1.9.0"], "versions sort as numbers, strays are skipped")
        assert(all.first?.text == "eleven", "a release carries its file's text")
        assert(ReleaseNotes.all(in: dir.appendingPathComponent("missing")).isEmpty, "no folder, no releases")
        assert(ReleaseNotes.all(in: nil).isEmpty, "no bundle folder, no releases")
    }

    static func releaseNotesOpenOnce() {
        let r = [Release(version: "1.11.0", text: "x")]
        assert(ReleaseNotes.shouldOpen(installed: "1.11.0", lastOpened: "1.10.0", available: r), "a new version with notes opens")
        assert(ReleaseNotes.shouldOpen(installed: "1.11.0", lastOpened: nil, available: r), "a fresh install opens too")
        assert(!ReleaseNotes.shouldOpen(installed: "1.11.0", lastOpened: "1.11.0", available: r), "only once per version")
        assert(!ReleaseNotes.shouldOpen(installed: "1.11.1", lastOpened: "1.11.0", available: r), "a version without a file opens nothing")
        let suite = UserDefaults(suiteName: "tack.selftest.\(UUID().uuidString)")!
        let prefs = NotePreferences(defaults: suite)
        assert(prefs.lastOpenedVersion == nil, "unset at first")
        prefs.lastOpenedVersion = "1.11.0"
        assert(prefs.lastOpenedVersion == "1.11.0", "the last opened version persists")
    }

    static func releaseCardCentring() {
        // A 400pt viewport, and the page can scroll from 0 to 432.
        func centre(_ card: ClosedRange<CGFloat>) -> CGFloat {
            ReleasesView.centredOffset(card: card, viewport: 400, limits: 0...432)
        }
        assert(centre(316...516) == 216, "a card is centred in the page")
        assert(centre(100...300) == 0, "the first card is centred by the room above it")
        assert(centre(532...732) == 432, "the last card is centred by the room below it")
        assert(centre(10...110) == 0, "never above the top of the page")
        assert(centre(316...1016) == 316, "a card taller than the page lines up its top, so its title shows")
    }

    static func appNotesRoundTrip() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("appnotes.json")
        let key = "selftest|" + UUID().uuidString  // unique: never clobbers a real note
        let n = Note(text: "hello", dx: 12, dy: 34)
        try! AppNotes.save(key: key, note: n, to: url)
        let loaded = try! AppNotes.load(key: key, from: url)
        assert(loaded == n, "app note round-trip mismatch")

        try! AppNotes.save(key: key, note: Note(text: "", dx: 12, dy: 34), to: url)
        let deleted = try! AppNotes.load(key: key, from: url)
        assert(deleted == nil, "empty text should delete the app note")
    }

    static func stableKeyMigration() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("appnotes.json")
        let id = UUID().uuidString
        let legacy = "selftest|old-title|\(id)"
        let stable = "selftest|\(id)"
        let n = Note(text: "migrate me", dx: 12, dy: 34)
        try! AppNotes.save(key: legacy, note: n, to: url)

        let migrated = try! AppNotes.load(key: stable, migrating: legacy, from: url)
        let stableNote = try! AppNotes.load(key: stable, from: url)
        let legacyNote = try! AppNotes.load(key: legacy, from: url)
        assert(migrated == n, "legacy note should migrate")
        assert(stableNote == n, "migrated note should use the stable key")
        assert(legacyNote == nil, "legacy title-dependent key should be removed")
    }

    static func notePreferencesPalette() {
        let suite = "selftest." + UUID().uuidString  // isolated: never touches the real palette
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = NotePreferences(defaults: defaults)

        let base = prefs.palette
        prefs.addColor("123456")
        assert(prefs.palette == base + ["123456"], "addColor should append")
        prefs.addColor("123456")
        assert(prefs.palette == base + ["123456"], "addColor should dedupe")
        prefs.removeColor("123456")
        assert(prefs.palette == base, "removeColor should drop the colour")

        // Never empty the palette: removing the last colour is a no-op.
        var only = prefs.palette
        while only.count > 1 { prefs.removeColor(only[0]); only = prefs.palette }
        let last = only[0]
        prefs.removeColor(last)
        assert(prefs.palette == [last], "palette must keep at least one colour")
    }

    static func keyComboRules() {
        assert(KeyCombo(keyCode: 45, flags: [.shift], key: "n") == nil, "⇧ alone is not enough")
        let n = KeyCombo(keyCode: 45, flags: [.control, .option, .capsLock, .numericPad], key: "N")!
        assert(n.flags == [.control, .option] && n.key == "n", "only ⌘⌃⌥⇧ survive, key lowercased")
        assert(KeyCombo(keyCode: 45, flags: [.command, .shift, .option, .control], key: "n")!.display == "⌃⌥⇧⌘N")
        assert(KeyCombo(keyCode: 49, flags: [.control], key: " ")!.display == "⌃Space")
        let f5 = String(UnicodeScalar(UInt16(NSF5FunctionKey))!)
        assert(KeyCombo(keyCode: 96, flags: [.command], key: f5)!.display == "⌘F5")
        assert(n.carbonModifiers == UInt32(controlKey | optionKey))
        assert(KeyCombo(plist: n.plist) == n, "plist round trip")
        assert(HotKeyAction.addNote.defaultCombo.display == "⌃⌥N" && HotKeyAction.openTack.defaultCombo.display == "⌃⌥H")
        // Shaped like CopySymbolicHotKeys' entries; arrows carry the fn bit 0x20000.
        let shot = KeyCombo(keyCode: 20, flags: [.command, .shift], key: "3")!
        let up = KeyCombo(keyCode: 126, flags: [.control], key: String(UnicodeScalar(UInt16(NSUpArrowFunctionKey))!))!
        let system: [[String: Any]] = [
            ["kHISymbolicHotKeyCode": 20, "kHISymbolicHotKeyModifiers": 768, "kHISymbolicHotKeyEnabled": true],
            ["kHISymbolicHotKeyCode": 126, "kHISymbolicHotKeyModifiers": 135168, "kHISymbolicHotKeyEnabled": true],
            ["kHISymbolicHotKeyCode": 45, "kHISymbolicHotKeyModifiers": 6144, "kHISymbolicHotKeyEnabled": false],
        ]
        assert(shot.collides(with: system), "⌘⇧3 is macOS's")
        assert(up.collides(with: system), "the fn bit is ignored")
        assert(!n.collides(with: system), "a disabled macOS shortcut doesn't count")
    }

    /// Built from real key presses, not hand-picked characters: non-character keys report raw
    /// layout codes through `characters(byApplyingModifiers:)`, every F-key the same one.
    static func keyComboFromRealEvents() {
        func combo(_ code: CGKeyCode) -> KeyCombo? {
            let cg = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
            cg.flags = [.maskControl, .maskAlternate]
            return NSEvent(cgEvent: cg).flatMap(KeyCombo.init(event:))
        }
        assert(combo(96)?.display == "⌃⌥F5", "F5")
        assert(combo(80)?.display == "⌃⌥F19", "F19")
        assert(combo(126)?.display == "⌃⌥↑", "an arrow")
        assert(combo(51)?.display == "⌃⌥⌫", "delete")
        assert(combo(117)?.display == "⌃⌥⌦", "forward delete is not ⌫")
    }

    static func hotKeyPersistence() {
        let suite = "selftest." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = NotePreferences(defaults: defaults)
        assert(prefs.hotKey(.addNote) == HotKeyAction.addNote.defaultCombo, "unset means the default")
        let x = KeyCombo(keyCode: 7, flags: [.command, .option], key: "x")!
        prefs.setHotKey(x, for: .addNote)
        assert(NotePreferences(defaults: defaults).hotKey(.addNote) == x, "a recorded combo persists")
        prefs.setHotKey(nil, for: .addNote)
        assert(prefs.hotKey(.addNote) == nil, "disabled stays disabled, not back to the default")
        assert(prefs.hotKey(.openTack) == HotKeyAction.openTack.defaultCombo, "actions are independent")
        defaults.set("garbage", forKey: "hotKey.openTack")
        assert(prefs.hotKey(.openTack) == HotKeyAction.openTack.defaultCombo, "an unreadable value falls back")
    }

    static func hotKeyRegistration() {
        let keys = HotKeys()
        // ⌃⌥⇧⌘F19: nobody's shortcut, so the real Tack running alongside can't interfere.
        let f19 = KeyCombo(keyCode: 80, flags: [.control, .option, .shift, .command], key: "x")!
        assert(keys.register(f19, for: .addNote), "a free combo registers")
        assert(!keys.register(f19, for: .openTack), "Carbon refuses the same combo twice in one process")
        assert(keys.register(nil, for: .addNote), "nil just drops it")
        assert(keys.register(f19, for: .openTack), "and then the other action can take it")
        keys.register(nil, for: .openTack)
    }

    static func recorderEndsOnClickAway() {
        _ = NSApplication.shared  // a window needs the app object, even one that never runs
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 100), styleMask: [.borderless],
            backing: .buffered, defer: false)
        let recorder = ShortcutRecorder(title: "Test")
        recorder.frame = NSRect(x: 0, y: 0, width: 180, height: 30)
        window.contentView?.addSubview(recorder)
        var cancelled = 0
        recorder.onCancel = { cancelled += 1 }
        func click(_ x: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: NSPoint(x: x, y: 10), modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        recorder.start()
        assert(recorder.handle(click(50)) != nil && cancelled == 0, "a click on the field passes through and keeps listening")
        assert(recorder.handle(click(300)) != nil && cancelled == 1, "a click anywhere else ends the recording")
        recorder.start()
        let escape = NSEvent(cgEvent: CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true)!)!
        assert(recorder.handle(escape) == nil && cancelled == 2, "Esc is swallowed and ends it")
    }

    static func centerNewNote() {
        let c = Coord.center(note: CGSize(width: 220, height: 170), window: CGSize(width: 500, height: 400))
        assert(c.dx == 140 && c.dy == 115, "a new note should start centred")
        // A window smaller than the note: it fills it, so there is nothing left to centre.
        let tight = Coord.center(note: CGSize(width: 220, height: 170), window: CGSize(width: 100, height: 100))
        assert(tight.dx == 0 && tight.dy == 0, "a note capped by the window sits at its top-left")
    }

    static func containResize() {
        let window = CGSize(width: 500, height: 400)
        // Right edge pushed past the border: cut there, left edge (dx) stays put.
        let right = Coord.contain(dx: 100, dy: 10, note: CGSize(width: 480, height: 50), window: window)
        assert(right.dx == 100 && right.size.width == 400, "right edge should stop at the border")
        // Top edge pushed above it: cut there, the bottom edge keeps its place (dy + height).
        let top = Coord.contain(dx: 10, dy: -30, note: CGSize(width: 50, height: 120), window: window)
        assert(top.dy == 0 && top.size.height == 90, "top edge should stop at the border")
        // Inside the window: untouched.
        let inside = Coord.contain(dx: 10, dy: 10, note: CGSize(width: 50, height: 60), window: window)
        assert(
            inside.dx == 10 && inside.dy == 10 && inside.size == CGSize(width: 50, height: 60),
            "a resize that fits should be left alone")
    }

    static func colorHexRoundTrip() {
        assert(
            Swatch.hex(from: Swatch.color(fromHex: "FFEB73")) == "FFEB73", "hex round-trip failed")
        assert(
            Swatch.hex(from: Swatch.color(fromHex: "bad")) == Swatch.defaultHex,
            "bad hex should fall back to default")
    }

    static func noteStoreRoundTrip() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let folder = dir.path

        let n = Note(text: "hello", dx: 12, dy: 34)
        try! NoteStore.save(folder: folder, note: n)
        let loaded = try! NoteStore.load(folder: folder)
        assert(loaded == n, "round-trip mismatch")

        try! NoteStore.save(folder: folder, note: Note(text: "", dx: 12, dy: 34))
        let deleted = try! NoteStore.load(folder: folder)
        assert(deleted == nil, "empty text should delete the note")
        assert(
            !FileManager.default.fileExists(atPath: NoteStore.fileURL(forFolder: folder).path),
            "file should be gone")
    }

    static func corruptJSONIsPreserved() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = NoteStore.fileURL(forFolder: dir.path)
        let corrupt = Data("{recover me".utf8)
        try! corrupt.write(to: url)

        do {
            _ = try NoteStore.load(folder: dir.path)
            assert(false, "invalid JSON must not look like a missing note")
        } catch NotePersistenceError.invalidJSON(_, let recovery, _) {
            assert(recovery != nil, "invalid JSON should get a recovery copy")
            assert((try? Data(contentsOf: recovery!)) == corrupt, "recovery copy changed the data")
        } catch {
            assert(false, "unexpected persistence error: \(error)")
        }

        do {
            try NoteStore.save(folder: dir.path, note: Note(text: "new", dx: 1, dy: 2))
            assert(false, "saving must not overwrite invalid JSON")
        } catch {}
        assert((try? Data(contentsOf: url)) == corrupt, "invalid original must remain untouched")
    }

    static func centralBackupKeepsPreviousVersion() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("appnotes.json")
        let old = Note(text: "first", dx: 1, dy: 2)
        let new = Note(text: "second", dx: 3, dy: 4)

        try! AppNotes.save(key: "old", note: old, to: url)
        try! AppNotes.save(key: "new", note: new, to: url)
        let current = try! AppNotes.load(key: "new", from: url)
        let backup = try! AppNotes.load(key: "old", from: url.appendingPathExtension("backup"))
        assert(current == new, "the current file should contain the new value")
        assert(backup == old, "the backup should preserve the previous complete value")
    }

    static func writeFailureIsReported() {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("missing")
        do {
            try NoteStore.save(folder: missing.path, note: Note(text: "nope", dx: 1, dy: 2))
            assert(false, "an unwritable destination must throw")
        } catch NotePersistenceError.write(let url, _) {
            assert(url == NoteStore.fileURL(forFolder: missing.path), "error should name the file")
        } catch {
            assert(false, "unexpected persistence error: \(error)")
        }
    }

    static func fitToWindow() {
        let note = CGSize(width: 220, height: 170)

        // Window bigger than the note -> shown at its desired size.
        var f = Coord.fit(desired: note, window: CGSize(width: 800, height: 600))
        assert(f == note, "a big window should not shrink the note: \(f)")

        // Window narrower and shorter than the note -> capped to the window, per axis.
        f = Coord.fit(desired: note, window: CGSize(width: 100, height: 90))
        assert(f == CGSize(width: 100, height: 90), "note must never exceed the window: \(f)")

        // Only one axis too small -> only that axis is capped.
        f = Coord.fit(desired: note, window: CGSize(width: 100, height: 600))
        assert(f == CGSize(width: 100, height: 170), "only the tight axis should cap: \(f)")
    }

    static func clampToWindow() {
        let note = CGSize(width: 220, height: 170)
        let win = CGSize(width: 800, height: 600)

        // already inside -> untouched
        var c = Coord.clamp(dx: 100, dy: 50, note: note, window: win)
        assert(c.dx == 100 && c.dy == 50, "inside should not move: \(c)")

        // past the right/bottom edge -> pulled back so the note's far edge sits on the border
        c = Coord.clamp(dx: 999, dy: 999, note: note, window: win)
        assert(c.dx == 580 && c.dy == 430, "should clamp to bottom-right: \(c)")

        // past the left/top edge -> pinned to the corner
        c = Coord.clamp(dx: -50, dy: -50, note: note, window: win)
        assert(c.dx == 0 && c.dy == 0, "should clamp to top-left: \(c)")

        // window smaller than the note -> corner, never a negative offset
        c = Coord.clamp(dx: 30, dy: 30, note: note, window: CGSize(width: 100, height: 100))
        assert(c.dx == 0 && c.dy == 0, "tiny window should pin to corner: \(c)")
    }

    static func debouncerCollapses() {
        let d = Debouncer(delay: 0.05)
        var hits: [Int] = []
        d.call { hits.append(1); return true }
        d.call { hits.append(2); return true }  // must cancel the first
        // Spinning the main run loop drains the main dispatch queue in a CLI process.
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        assert(hits == [2], "only the last scheduled block should fire: \(hits)")

        d.call { hits.append(3); return true }
        d.flush()
        assert(hits == [2, 3], "flush should run the pending block immediately: \(hits)")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        assert(hits == [2, 3], "a flushed block must not run again: \(hits)")

        d.call { hits.append(4); return true }
        d.cancel()
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        assert(hits == [2, 3], "cancel should drop the pending block: \(hits)")

        var attempts = 0
        d.call {
            attempts += 1
            return attempts > 1
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        assert(attempts == 1, "the scheduled save should have failed once")
        assert(d.flush() && attempts == 2, "flush should retry retained failed work")
    }

    static func coordFlip() {
        // primary height 1000, window top-left (100,50), offset (20,40) -> note TL (120,90) -> Cocoa y 910
        let p = Coord.cocoaTopLeft(
            finderLeft: 100, finderTop: 50, dx: 20, dy: 40, primaryHeight: 1000)
        assert(p.x == 120 && p.y == 910, "coord flip wrong: \(p)")

        // The round trip: offsets() must be cocoaTopLeft()'s exact inverse, or a drag would
        // shift the note by the drift every time the delegate recomputes dx/dy.
        // cocoaTopLeft returns the note's top-left in Cocoa coords, which is the frame's maxY.
        let back = Coord.offsets(
            noteMinX: Double(p.x), noteCocoaMaxY: Double(p.y),
            finderLeft: 100, finderTop: 50, primaryHeight: 1000)
        assert(back.dx == 20 && back.dy == 40, "flip round trip drifted: \(back)")
    }
}

/// A Container with in-memory storage, so the lookup and promotion logic can be tested
/// without an app, a window, or an Accessibility grant. This is the payoff of the class
/// over the old enum.
private enum FakeWriteError: Error { case blocked }

final class FakeContainer: Container {
    private var storage: [String: Note] = [:]
    private let ident: [String]
    private let stableFinestKey: String?
    var failingLevel: Int?
    var writes: [Int] = []

    init(path: [String], finestKey: String? = nil) {
        self.ident = path
        self.stableFinestKey = finestKey
    }

    override var path: [String] { ident }
    override var finestKey: String? { stableFinestKey }
    override func note(at level: Int) throws -> Note? { storage[key(at: level)] }
    override func write(_ note: Note, at level: Int) throws {
        writes.append(level)
        if failingLevel == level { throw FakeWriteError.blocked }
        storage[key(at: level)] = note.isDeletion ? nil : note
    }
}

extension SelfTest {
    static func containerKeys() {
        let p = ["com.foo.Bar", "doc.txt"]
        assert(Container.key(path: p, level: 0) == "com.foo.Bar", "app level should be the bundle ID")

        // The no-migration guarantee: identical to the `bundle + "|" + ident` key the app wrote
        // before Container existed. If this fails, every existing app note is orphaned.
        assert(Container.key(path: p, level: 1) == "com.foo.Bar|doc.txt", "key format changed")

        assert(Container.key(path: ["a", "b", "c"], level: 1) == "a|b", "should join a prefix only")
        assert(Container.key(path: ["a", "b", "c"], level: 2) == "a|b|c", "finest should join all")

        let stable = FakeContainer(path: ["app", "old title", "tab-id"], finestKey: "app|tab-id")
        assert(stable.key(at: 0) == "app", "stable tab key must not change coarser levels")
        assert(stable.key(at: 1) == "app|old title", "window level should retain its own identity")
        assert(stable.key(at: 2) == "app|tab-id", "tab key must exclude the mutable title")
        assert(stable.focusKey == "app|tab-id", "focus identity should use the stable tab key")
        let renamed = FakeContainer(path: ["app", "new title", "tab-id"], finestKey: "app|tab-id")
        assert(renamed.focusKey == stable.focusKey, "a title change must not change tab identity")
    }

    static func containerLoadFallback() {
        let c = FakeContainer(path: ["app", "win", "tab"])
        let n = Note(text: "hi", dx: 1, dy: 2)

        let empty = try! c.load()
        assert(empty == nil, "no note anywhere should not resolve")

        try! c.write(n, at: 1)  // a window-level note
        guard let hit = try! c.load() else {
            assert(false, "a window note should be visible from the tab")
            return
        }
        assert(hit.note == n && hit.level == 1, "should fall back to the window level: \(hit)")

        try! c.write(Note(text: "tab", dx: 3, dy: 4), at: 2)
        let finest = try! c.load()
        assert(finest?.level == 2, "the finest note wins when both exist")
    }

    static func containerPromotion() {
        let c = FakeContainer(path: ["app", "win", "tab"])
        let n = Note(text: "hi", dx: 1, dy: 2)
        try! c.write(n, at: 2)

        try! c.move(n, from: 2, to: 1)
        let old = try! c.note(at: 2)
        let promoted = try! c.note(at: 1)
        let loaded = try! c.load()
        assert(old == nil, "the old key should be gone after promotion")
        assert(promoted == n, "the note should live at the window level now")
        assert(loaded?.level == 1, "and lookup should find it there")
        assert(c.pinLevels == [0, 1, 2], "a plain surface offers every level")
        let tabbed = FakeContainer(path: ["app", "title", "url"], finestKey: "app|url")
        assert(tabbed.pinLevels == [0, 2], "a title-keyed window is not a place to pin")

        let other = Note(text: "other", dx: 0, dy: 0)
        try! c.write(other, at: 0)
        do {
            try c.move(n, from: 1, to: 0)
            assert(false, "moving onto an occupied level must throw")
        } catch {}
        let kept = try! c.note(at: 0)
        let unmoved = try! c.note(at: 1)
        assert(kept == other && unmoved == n, "a refused move must leave both notes as they were")
    }

    static func containerMovePreservesSourceOnFailure() {
        let c = FakeContainer(path: ["app", "win", "tab"])
        let n = Note(text: "safe", dx: 1, dy: 2)
        try! c.write(n, at: 2)
        c.writes = []
        c.failingLevel = 1

        do {
            try c.move(n, from: 2, to: 1)
            assert(false, "a failed destination write must throw")
        } catch {}
        assert(c.writes == [1], "destination must be attempted before source deletion")
        let source = try! c.note(at: 2)
        assert(source == n, "a failed destination write must preserve the source")

        c.writes = []
        c.failingLevel = 2
        do {
            try c.move(n, from: 2, to: 1)
            assert(false, "a failed source deletion must throw")
        } catch {}
        assert(c.writes == [1, 2], "move must write destination, then delete source")
        let duplicatedSource = try! c.note(at: 2)
        let destination = try! c.note(at: 1)
        assert(duplicatedSource == n && destination == n, "failure may duplicate, never lose the note")
    }

    static func finderContainerRoundTrip() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let c = FinderContainer(folder: dir.path)
        assert(c.path == ["com.apple.finder", dir.path], "finder path wrong: \(c.path)")

        // A folder note can't be promoted: it lives in a .tack.json *inside* the folder,
        // so level 0 ("all of Finder") would have no file to live in.
        assert(c.minLevel == 1, "Finder should not offer promotion")
        assert(c.finestLevel == 1, "finder path should be two components")

        let n = Note(text: "hi", dx: 1, dy: 2)
        try! c.write(n, at: 1)
        guard let hit = try! c.load() else {
            assert(false, "finder note should round-trip")
            return
        }
        assert(hit.note == n && hit.level == 1, "finder round-trip mismatch: \(hit)")

        try! c.write(Note(text: "", dx: 1, dy: 2), at: 1)
        let deleted = try! c.load()
        assert(deleted == nil, "empty text should delete the folder note")
    }

    static func genericKeyMatchesLegacyFormat() {
        // Belt and braces alongside containerKeys(): the generic container's finest key must
        // be exactly what AXWindows.focused built before Container existed.
        let legacy = "com.foo.Bar" + "|" + "Untitled 1"
        assert(
            Container.key(path: ["com.foo.Bar", "Untitled 1"], level: 1) == legacy,
            "generic key drifted from the legacy format — existing notes would orphan")
    }

    static func genericIdentityFallsBackToTitle() {
        let id = GenericAppContainer.identity
        assert(id("file:///a.pdf", "a.pdf") == "file:///a.pdf", "a document wins over the title")
        assert(id(nil, "Settings") == "Settings", "no document → the title")
        // Electron apps such as Notion report an empty AXDocument instead of none.
        assert(id("", "My page") == "My page", "an empty document must fall back to the title")
        assert(id("", "") == nil && id(nil, nil) == nil, "nothing to name the window by → no container")
    }

    static func levelLabels() {
        // 3-part path (a browser tab): app / window / tab
        assert(LevelName.label(level: 0, of: 3) == "Pin to this app", "level 0 is always the app")
        // The pill's picker wears one symbol per level: distinct, and real on this macOS.
        let symbols = (0...2).map { LevelName.symbol(level: $0, of: 3) }
        assert(Set(symbols).count == 3, "app, window and tab need three different symbols")
        assert(LevelName.symbol(level: 1, of: 2) == symbols[1], "a 2-part path ends at a window")
        for name in symbols + ["rectangle.stack.fill", "arrow.up.forward.app.fill", "arrow.down.right.and.arrow.up.left", "gearshape.fill"] {
            let found = NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
            assert(found, "\(name) is not an SF Symbol here — its dot would be blank")
        }
        assert(LevelName.label(level: 1, of: 3) == "Pin to this window", "middle is the window")
        assert(LevelName.label(level: 2, of: 3) == "Pin to this tab", "deepest of 3 is the tab")

        // 2-part path (a plain app window, or Preview where AXDocument already names the tab):
        // the deepest level is the window itself, not a tab.
        assert(LevelName.label(level: 0, of: 2) == "Pin to this app", "level 0 is always the app")
        assert(LevelName.label(level: 1, of: 2) == "Pin to this window", "deepest of 2 is a window")
    }

    static func markdownSpans() {
        func styles(_ s: String) -> [Markdown.Style] { Markdown.spans(in: s).map(\.style) }

        // Content excludes the markers, and both marker runs are reported so they can be dimmed.
        let b = Markdown.spans(in: "a **milk** b")
        assert(b.count == 1 && b[0].style == .inline(.bold), "one bold span expected: \(b)")
        assert(b[0].content == NSRange(location: 4, length: 4), "content should be 'milk': \(b[0])")
        assert(
            b[0].markers == [NSRange(location: 2, length: 2), NSRange(location: 8, length: 2)],
            "markers should be the two '**': \(b[0])")

        // The lookaround guard: the inner '*' of '**' must not read as italic.
        assert(
            styles("**bold**") == [.inline(.bold)],
            "italic fired inside bold: \(styles("**bold**"))")
        assert(styles("*it*") == [.inline(.italic)], "italic")
        assert(styles("_it_") == [.inline(.italic)], "underscore italic")
        assert(styles("snake_case_here").isEmpty, "underscores inside a word are not italic")

        // First claim wins, and code claims first.
        assert(
            styles("`**x**`") == [.inline(.code)],
            "code should claim its span: \(styles("`**x**`"))")

        let h = Markdown.spans(in: "## Shopping")
        assert(h.count == 1 && h[0].style == .heading(2), "should be an h2: \(h)")
        assert(
            h[0].content == NSRange(location: 3, length: 8), "content should be 'Shopping': \(h[0])")
        assert(styles("# a") == [.heading(1)] && styles("### a") == [.heading(3)], "levels 1 and 3")
        assert(styles("#### a").isEmpty, "four hashes is not a heading we style")

        // A todo line must never also read as a bullet.
        assert(styles("- [ ] pay rent") == [.todo(done: false)], "unticked: \(styles("- [ ] pay rent"))")
        assert(styles("- [x] pay rent") == [.todo(done: true)], "ticked")
        assert(styles("- [X] pay rent") == [.todo(done: true)], "uppercase X ticks too")
        assert(styles("- milk") == [.bullet], "plain bullet")

        assert(styles("~~gone~~") == [.inline(.strike)], "strike")
        assert(styles("just text").isEmpty, "plain text has no spans — the no-migration case")
        assert(styles("**foo").isEmpty, "unterminated bold is not a span")

        // Line rules are reported before inline ones, so styling composes rather than flattens.
        assert(
            styles("- **milk** 2L") == [.bullet, .inline(.bold)],
            "bullet then bold: \(styles("- **milk** 2L"))")
        assert(styles("# Shopping\n- milk") == [.heading(1), .bullet], "line rules match per line")
    }

    static func markdownInlineClosing() {
        // The autoformat trigger: a pattern is consumed only when its closing marker is under the
        // caret, so typing the final delimiter is what fires it.
        let b = Markdown.inlineClosingAt(8, in: "**bold**")
        assert(b?.style == .bold && b?.range == NSRange(location: 0, length: 8), "bold closes at 8")
        assert(Markdown.inlineClosingAt(5, in: "**bold**") == nil, "no completion mid-span")

        let c = Markdown.inlineClosingAt(3, in: "`x`")
        assert(c?.style == .code && c?.range == NSRange(location: 0, length: 3), "code closes at 3")

        assert(Markdown.inlineClosingAt(3, in: "*i* z")?.style == .italic, "italic closes at its '*'")
        assert(Markdown.inlineClosingAt(5, in: "*i* z") == nil, "caret past the span doesn't fire")
    }

    static func markdownParse() {
        func font(_ a: NSAttributedString, _ i: Int) -> NSFont? {
            a.attribute(.font, at: i, effectiveRange: nil) as? NSFont
        }
        func isBold(_ f: NSFont?) -> Bool {
            f.map { NSFontManager.shared.traits(of: $0).contains(.boldFontMask) } ?? false
        }

        // Inline markers are consumed into an attribute; the asterisks are gone from the string.
        let bold = MarkdownDocument.parse("**milk**")
        assert(bold.string == "milk", "the ** should be gone: \(bold.string.debugDescription)")
        assert(
            (bold.attribute(.tackInline, at: 0, effectiveRange: nil) as? String) == "bold"
                && isBold(font(bold, 0)), "content should be marked and rendered bold")

        // '#' is consumed too; the line carries a heading level and heading font.
        let h = MarkdownDocument.parse("# Title")
        assert(h.string == "Title", "the '# ' should be gone: \(h.string.debugDescription)")
        assert((h.attribute(.tackHeading, at: 0, effectiveRange: nil) as? Int) == 1, "h1 level")
        assert(font(h, 0)?.pointSize == 18, "h1 should be 18pt")

        // Heading + bold compose: bold inside a heading stays heading-sized.
        let hb = MarkdownDocument.parse("# **Big**")
        assert(hb.string == "Big", "both markers gone: \(hb.string.debugDescription)")
        assert(font(hb, 0)?.pointSize == 18 && isBold(font(hb, 0)), "heading-sized and bold")

        // List syntax becomes a semantic image attachment plus a space, so content starts at 2.
        let bullet = MarkdownDocument.parse("- milk")
        assert(bullet.string == "\u{FFFC} milk", "bullet should become an attachment")
        assert(ListGlyph.at(bullet, 0) == .bullet, "bullet attachment should retain its meaning")

        let open = MarkdownDocument.parse("- [ ] task")
        assert(open.string == "\u{FFFC} task", "open todo should become an attachment")
        assert(ListGlyph.at(open, 0) == .todoOpen, "open todo attachment should retain its meaning")
        assert(open.attribute(.strikethroughStyle, at: 2, effectiveRange: nil) == nil, "open todo not struck")

        let done = MarkdownDocument.parse("- [x] done")
        assert(done.string == "\u{FFFC} done", "done todo should become an attachment")
        assert(ListGlyph.at(done, 0) == .todoDone, "done todo attachment should retain its meaning")
        assert(
            done.attribute(.strikethroughStyle, at: 2, effectiveRange: nil) != nil,
            "a done todo strikes its content")
        let attachment = done.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
        assert(attachment?.image?.size == NSSize(width: 14, height: 14), "marker image should be crisp at 14pt")
    }

    static func markdownListEditing() {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        tv.string = "- "
        tv.setSelectedRange(NSRange(location: 2, length: 0))
        assert(MarkdownInput.listRule(tv), "typing '- ' should create a bullet")
        guard let ts = tv.textStorage else {
            assert(false, "text view needs storage")
            return
        }
        assert(ListGlyph.at(ts, 0) == .bullet, "live bullet should be an attachment")

        ts.append(NSAttributedString(string: "milk", attributes: MarkdownStyle.base))
        tv.setSelectedRange(NSRange(location: ts.length, length: 0))
        assert(
            MarkdownInput.handle(#selector(NSStandardKeyBindingResponding.insertNewline(_:)), tv),
            "Enter should continue a bullet list")
        assert(ListGlyph.at(ts, 7) == .bullet, "continued list should use a bullet attachment")
        assert(MarkdownDocument.serialize(ts) == "- milk\n- ", "live bullet list should serialize")
    }

    /// ⌘B over a list used to replace every attribute in the selection, list markers included.
    static func inlineToggleKeepsListMarkers() {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        let source = "# t\n- a\n- [x] b"
        tv.textStorage?.setAttributedString(MarkdownDocument.parse(source))
        tv.setSelectedRange(NSRange(location: 0, length: (tv.string as NSString).length))
        MarkdownInput.toggle(.bold, tv)
        let bold = tv.textStorage.map(MarkdownDocument.serialize)
        assert(bold == "# **t**\n- **a**\n- [x] **b**", "bold must keep headings and markers: \(bold ?? "")")
        MarkdownInput.toggle(.bold, tv)
        let plain = tv.textStorage.map(MarkdownDocument.serialize)
        assert(plain == source, "toggling back must restore the note: \(plain ?? "")")

        // Un-heading a line keeps the bold inside it.
        tv.textStorage?.setAttributedString(MarkdownDocument.parse("# a **b**"))
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        _ = MarkdownInput.handle(#selector(NSStandardKeyBindingResponding.deleteBackward(_:)), tv)
        let body = tv.textStorage.map(MarkdownDocument.serialize)
        assert(body == "a **b**", "backspace at a heading's start must keep inline styles: \(body ?? "")")
    }

    /// Saving an empty note removes it from the file; the disk sync must not read that as a deletion from outside and take the note off the screen.
    static func emptyNoteSurvivesItsOwnSave() {
        let fresh = Note(text: "", dx: 10, dy: 10)
        assert(!AppDelegate.deletedElsewhere(seen: fresh), "a new, still empty note stays up")
        let written = Note(text: "words", dx: 10, dy: 10)
        assert(AppDelegate.deletedElsewhere(seen: written), "a note with words that left the file goes")
        assert(AppDelegate.deletedElsewhere(seen: nil), "nothing known about it: the file decides")
    }

    static func trackingBacksOff() {
        assert((0..<30).allSatisfy(AppDelegate.samples), "a window that just moved is read every frame")
        let idle = (30..<90).filter(AppDelegate.samples).count
        assert(idle == 10, "a still window is read one frame in six: \(idle)")
    }

    /// The browser lookup: a search records the way to its hit, and that way is reusable.
    static func treePathIsRemembered() {
        // Each node is its own list of children; the leaf "web" is the target.
        indirect enum Tree { case node(String, [Tree]) }
        let kids: (Tree) -> [Tree] = { if case .node(_, let k) = $0 { return k } else { return [] } }
        let isWeb: (Tree) -> Bool = { if case .node("web", _) = $0 { return true } else { return false } }
        let tree = Tree.node("win", [
            .node("toolbar", [.node("button", [])]),
            .node("group", [.node("tabs", []), .node("web", [])]),
        ])
        var path: [Int] = []
        let hit = AXWindows.find(from: tree, path: &path, children: kids, match: isWeb)
        assert(hit != nil && path == [1, 1], "the search should record the way to its hit: \(path)")
        assert(
            AXWindows.follow(path, from: tree, children: kids, match: isWeb) != nil,
            "a remembered path should lead back to the web area")
        assert(
            AXWindows.follow([0, 0], from: tree, children: kids, match: isWeb) == nil,
            "a path that lands on something else is a miss")
        assert(
            AXWindows.follow([1, 5], from: tree, children: kids, match: isWeb) == nil,
            "a path past the end of a level is a miss, not a crash")
    }

    /// A note keeps following its own window once its app is in the background, and hides
    /// under whatever other app's window covers it.
    static func windowPicking() {
        func win(_ pid: Int, _ number: Int, x: CGFloat, layer: Int = 0) -> [String: Any] {
            [
                kCGWindowOwnerPID as String: pid, kCGWindowNumber as String: number,
                kCGWindowLayer as String: layer,
                kCGWindowBounds as String: CGRect(x: x, y: 0, width: 100, height: 100)
                    .dictionaryRepresentation,
            ]
        }
        // front to back: a floating note, another app, our app's sheet, our app's document
        let screen = [win(9, 1, x: 0, layer: 3), win(2, 20, x: 200), win(1, 11, x: 400), win(1, 10, x: 600)]

        let front = WindowServer.pick(from: screen, pid: 1, number: nil)
        assert(front?.number == 11, "no number means the app's frontmost window")
        let doc = WindowServer.pick(from: screen, pid: 1, number: 10)
        assert(doc?.frame.bounds.minX == 600, "a number follows that window, not the frontmost")
        assert(
            doc?.frame.covering == [CGRect(x: 200, y: 0, width: 100, height: 100)],
            "only other apps' normal windows cover it: \(String(describing: doc?.frame.covering))")
        assert(WindowServer.pick(from: screen, pid: 1, number: 99) == nil, "a window that left the screen is no window")
    }

    /// Window lists recorded on a 1440×900 screen: at rest, in the middle of a swipe to the next desktop, and with Mission Control open.
    static func rearrangingIsDetected() {
        func dock(x: CGFloat, y: CGFloat = 0, w: CGFloat = 1440, h: CGFloat = 900, layer: Int = -2_147_483_624) -> [String: Any] {
            [
                kCGWindowOwnerName as String: "Dock", kCGWindowLayer as String: layer,
                kCGWindowBounds as String: CGRect(x: x, y: y, width: w, height: h).dictionaryRepresentation,
            ]
        }
        let app: [String: Any] = [
            kCGWindowOwnerName as String: "Ghostty", kCGWindowLayer as String: 0,
            kCGWindowBounds as String: CGRect(x: 510, y: 25, width: 1440, height: 875).dictionaryRepresentation,
        ]
        let screen = [CGRect(x: 0, y: 0, width: 1440, height: 900)]
        let bar = dock(x: 0, y: 826, h: 74, layer: 20)  // the Dock itself
        assert(!WindowServer.isRearranging(in: [bar, app, dock(x: 0)], displays: screen), "one wallpaper, where the screen is: at rest")
        let swipe = [app, dock(x: -1556, y: 33, w: 117, h: 97, layer: -2_147_483_603), dock(x: 1640), dock(x: -1368), dock(x: 136)]
        assert(WindowServer.isRearranging(in: swipe, displays: screen), "wallpapers off the screen's own rect: mid-swipe")
        assert(WindowServer.isRearranging(in: [dock(x: 1)], displays: screen), "the first pixel of a swipe counts")
        let two = screen + [CGRect(x: 1440, y: 0, width: 1440, height: 900)]
        assert(!WindowServer.isRearranging(in: [dock(x: 0), dock(x: 1440)], displays: two), "a second screen's wallpaper is at rest too")
        assert(!WindowServer.isRearranging(in: [dock(x: 300, w: 500, h: 400)], displays: screen), "a Dock window that is no wallpaper says nothing")
        // Mission Control: the wallpaper hasn't moved, but the Dock has a window among the normal ones.
        assert(WindowServer.isRearranging(in: [app, dock(x: 0, layer: 0), dock(x: 0)], displays: screen), "a normal-level Dock window: Mission Control")
    }

    static func finderReplyParsing() {
        let hit = FinderWatcher.parse("/Users/me/a|b/|61,288,1221,1033")
        assert(hit?.path == "/Users/me/a|b/", "a bar in a folder name is part of the path")
        assert(
            hit?.bounds == CGRect(x: 61, y: 288, width: 1160, height: 745),
            "left,top,right,bottom should become a rect: \(String(describing: hit?.bounds))")
        assert(FinderWatcher.parse("NONE") == nil, "no Finder window is no folder")
        assert(FinderWatcher.parse("/a|1,2,3") == nil, "a short reply is no folder")

        let folder = CGRect(x: 61, y: 288, width: 1160, height: 745)
        assert(FinderWatcher.near(folder, folder.offsetBy(dx: 1, dy: 0)), "rounding slack")
        assert(!FinderWatcher.near(folder, folder.offsetBy(dx: 40, dy: 0)), "another window is not it")
    }

    /// A script that doesn't compile fails every poll without a word, and that app's notes never show. Compiling sends the app nothing.
    static func appleScriptsCompile() {
        for (name, script) in [("Finder", FinderWatcher.script), ("Terminal", TerminalContainer.ttyScript)] {
            var error: NSDictionary?
            let compiled = script?.compileAndReturnError(&error) == true
            assert(compiled, "the \(name) script must compile: \(error ?? [:])")
        }
    }

    static func updateVersions() {
        assert(Updater.isNewer("1.10.0", than: "1.9.2"), "versions compare as numbers, not text")
        assert(Updater.isNewer("v1.7.0", than: "1.6.0"), "a tag's v is ignored")
        assert(Updater.isNewer("2.0.0", than: "1.99.99"), "major wins")
        assert(!Updater.isNewer("1.6.0", than: "1.6.0"), "the same version is no update")
        assert(!Updater.isNewer("1.7", than: "1.7.0"), "a missing part is 0")
        assert(!Updater.isNewer("1.5.9", than: "1.6.0"), "an older release is no update")
        assert(Updater.isNewer("0.0.1", than: "garbage"), "an unreadable installed version is 0.0.0")
    }

    static func updateReleaseParsing() {
        let json = Data("""
            {"tag_name": "v1.7.0", "html_url": "https://github.com/o/r/releases/tag/v1.7.0",
             "assets": [
               {"name": "Tack-v1.7.0-intel.zip", "browser_download_url": "https://x/intel.zip"},
               {"name": "Tack-v1.7.0-apple-silicon.zip", "browser_download_url": "https://x/arm.zip"}]}
            """.utf8)
        let arm = try! Updater.release(from: json, appleSilicon: true)
        assert(arm?.version == "1.7.0", "the version drops the tag's v: \(String(describing: arm))")
        assert(arm?.download.absoluteString == "https://x/arm.zip", "Apple silicon gets its own zip")
        let intel = try! Updater.release(from: json, appleSilicon: false)
        assert(intel?.download.absoluteString == "https://x/intel.zip", "Intel gets its own zip")

        let half = Data(#"{"tag_name": "v1.8.0", "html_url": "https://x", "assets": []}"#.utf8)
        assert(try! Updater.release(from: half, appleSilicon: true) == nil, "no zip yet is no update")

        let repo = Data(#"{"name": "tack", "stargazers_count": 42, "forks_count": 3}"#.utf8)
        assert(try! Updater.stars(from: repo) == 42, "the star count comes from stargazers_count")
    }

    /// Issue #13: a save must not write the old words over a file a script has rewritten.
    static func mergeKeepsNewerFile() {
        let seen = Note(text: "old", dx: 1, dy: 1)
        let disk = Note(text: "from the script", dx: 1, dy: 1)
        let dragged = Note(text: "old", dx: 50, dy: 60)
        let merged = Note.merge(mine: dragged, seen: seen, disk: disk)
        assert(merged.text == "from the script", "a drag keeps the file's words")
        assert(merged.dx == 50 && merged.dy == 60, "and still moves the note")

        let typed = Note(text: "typed now", dx: 1, dy: 1)
        assert(Note.merge(mine: typed, seen: seen, disk: disk) == typed, "what the user typed wins")

        // Each field on its own: the user recolours while a script rewrites the text.
        var recoloured = seen
        recoloured.color = "AEC6FF"
        let both = Note.merge(mine: recoloured, seen: seen, disk: disk)
        assert(both.text == "from the script" && both.color == "AEC6FF", "both changes survive: \(both)")
        assert(Note.merge(mine: dragged, seen: seen, disk: seen) == dragged, "nobody else wrote: as is")
        assert(Note.merge(mine: dragged, seen: nil, disk: disk) == dragged, "nothing seen yet: as is")
        assert(Note.merge(mine: dragged, seen: seen, disk: nil) == dragged, "file gone: as is")

        let pending = Debouncer(delay: 60)
        assert(!pending.isPending, "nothing scheduled, nothing pending")
        pending.call { true }
        assert(pending.isPending, "a scheduled save is pending until it runs")
        pending.flush()
        assert(!pending.isPending, "a run save is no longer pending")
    }

    static func markdownRoundTrip() {
        // The backward-compat guarantee: a note saved as markdown must survive parse -> serialize
        // unchanged, so .tack.json stays markdown and pre-Notion notes keep working.
        let corpus = [
            "**bold**", "*italic*", "`code`", "~~strike~~",
            "# Heading", "## Two", "### Three",
            "- item", "- [ ] task", "- [x] done",
            "# **Big**", "- **milk** 2L",
            "plain text",
            "# Title\nsome **bold** here\n- a\n- b",
            "",
        ]
        // Every face, because switching one re-parses the buffer through this round trip: what a
        // note is set in must never reach the file.
        for family in NoteFont.allCases {
            MarkdownStyle.family = family
            for md in corpus {
                let round = MarkdownDocument.serialize(MarkdownDocument.parse(md))
                assert(
                    round == md,
                    "round-trip in \(family) changed \(md.debugDescription) -> \(round.debugDescription)")
            }
        }
        MarkdownStyle.family = .sans
    }

    static func fontFaces() {
        assert(NoteFont(rawValue: "wat") == nil, "an unknown face falls back to the default")
        // Distinct faces, or the font picker would offer three identical choices.
        let faces = Set(NoteFont.allCases.map { $0.font(ofSize: 14).fontName })
        assert(faces.count == NoteFont.allCases.count, "the three faces should differ: \(faces)")
        // Every choice is the same circle, whatever the face measures — the picker's strip is
        // laid out on that assumption.
        for face in NoteFont.allCases {
            let dot = face.dotImage(size: 16).size
            assert(dot.width == dot.height, "\(face)'s dot should stay a circle: \(dot)")
        }
    }

    /// The pill's two shapes: a circle at rest, wider when hovered, and never wider than the
    /// narrowest note it has to sit in.
    /// Every glyph a pill dot wears — the "T" of each face and each SF Symbol — must sit in the
    /// middle of its dot by what is actually drawn, not by its padded box.
    static func dotGlyphsAreCentred() {
        let square = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { _ in
            NSColor.black.setFill()
            NSRect(x: 2, y: 3, width: 4, height: 5).fill()
            return true
        }
        assert(square.inkBounds == NSRect(x: 2, y: 3, width: 4, height: 5), "ink is what is drawn: \(square.inkBounds)")

        let glyphs: [(String, NSImage)] =
            NoteFont.allCases.map { face in
                let label = NSAttributedString(string: "T", attributes: [.font: face.font(ofSize: 11)])
                return ("T in \(face)", NSImage(size: label.size(), flipped: false) { _ in label.draw(at: .zero); return true })
            }
            + ["trash.fill", "square.grid.2x2.fill", "macwindow", "doc.fill"].map { name in
                (name, NSImage(systemSymbolName: name, accessibilityDescription: nil)!
                    .withSymbolConfiguration(.init(pointSize: 8, weight: .semibold))!)
            }
        for (name, glyph) in glyphs {
            let canvas = NSRect(x: 0, y: 0, width: 16, height: 16)
            let placed = NSImage(size: canvas.size, flipped: false) { rect in
                glyph.drawInkCentered(in: rect)
                return true
            }
            let ink = placed.inkBounds
            let off = max(abs(ink.midX - canvas.midX), abs(ink.midY - canvas.midY))
            assert(off <= 0.25, "\(name) is \(off)pt off-centre in its dot: \(ink)")
        }
    }

    static func pillGeometry() {
        let closed = NotePill.pillClosedSize
        assert(closed.width == closed.height, "closed, the pill should be a circle: \(closed)")
        let open = NotePill.pillOpenSize
        assert(open.width > closed.width, "hovering should widen the pill")
        assert(open.height == closed.height, "only the width moves, so the corner radius holds")
        assert(
            open.width + NotePill.pillInset * 2 <= NotePreferences.shared.minSize.width,
            "the open pill should fit the smallest note: \(open.width)")

        // The picker's strip is cut to what the note can hold — inverting pillSize, so the two
        // can't drift apart. One dot is the floor: a picker with nothing in it is a dead end.
        assert(NotePill.pillDots(fitting: 10) == 1, "a hopeless width should still offer one dot")
        for width in [100.0, 160.0, 220.0, 400.0] as [CGFloat] {
            let n = NotePill.pillDots(fitting: width)
            let fits = NotePill.pillSize(dots: n).width + NotePill.pillInset * 2 <= width
            assert(fits, "\(n) dots should fit a \(width)pt note")
            assert(
                NotePill.pillSize(dots: n + 1).width + NotePill.pillInset * 2 > width,
                "\(n) dots is short of what fits a \(width)pt note")
        }
        assert(
            NotePill.pillDots(fitting: NotePreferences.shared.defaultSize.width)
                >= NotePreferences.shared.palette.count,
            "the preset palette should fit a default-sized note")
    }

    /// Blocks own their style: anywhere inside a heading block reports that heading, including its
    /// very start, where the caret's neighbour is the previous block's newline.
    static func blockStyleAtCaret() {
        let doc = MarkdownDocument.parse("# Title\nbody\n## Two")
        let start = (doc.string as NSString).range(of: "Title").location
        assert(MarkdownInput.blockHeading(doc, at: start) == 1, "block start should still be H1")
        assert(MarkdownInput.blockHeading(doc, at: start + 3) == 1, "mid-block should be H1")
        let body = (doc.string as NSString).range(of: "body").location
        assert(MarkdownInput.blockHeading(doc, at: body) == nil, "a body block has no heading")
        assert(
            MarkdownInput.blockHeading(doc, at: (doc.string as NSString).range(of: "Two").location) == 2,
            "the last block should be H2")
        // An empty block carries no mark, so there is nothing to report.
        let blank = MarkdownDocument.parse("a\n\nb")
        assert(MarkdownInput.blockHeading(blank, at: 2) == nil, "an empty block reports no heading")
    }

    /// Block mode's walk: Esc selects the caret's block, ↑/↓ step, Enter re-enters at its end.
    static func blockNavigation() {
        let text = "# Title\nbody\n\nlast" as NSString
        let first = Blocks.range(in: text, at: 3)
        assert(text.substring(with: first) == "# Title\n", "the caret's block is its paragraph")
        assert(Blocks.step(from: first, by: -1, in: text) == nil, "nothing above the first block")

        let second = Blocks.step(from: first, by: 1, in: text)!
        assert(text.substring(with: second) == "body\n", "↓ should step to the next block")
        assert(Blocks.step(from: second, by: -1, in: text) == first, "↑ should step back")

        let blank = Blocks.step(from: second, by: 1, in: text)!
        assert(text.substring(with: blank) == "\n", "an empty block is a block")
        let last = Blocks.step(from: blank, by: 1, in: text)!
        assert(Blocks.step(from: last, by: 1, in: text) == nil, "nothing below the last block")

        // Enter drops in after the text, never after the newline (that is the next block).
        assert(Blocks.contentEnd(first, in: text) == 7, "caret lands at the end of the block's text")
        assert(Blocks.contentEnd(last, in: text) == text.length, "a block without a newline ends at its end")
    }

    /// Backspace on an empty last block used to read an attribute one past the end of the text and
    /// take the app down with it. Nothing to handle here — it falls through to the text view.
    static func backspaceAtTheEnd() {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        tv.textStorage?.setAttributedString(MarkdownDocument.parse("a\n"))
        tv.setSelectedRange(NSRange(location: 2, length: 0))
        let handled = MarkdownInput.handle(
            #selector(NSStandardKeyBindingResponding.deleteBackward(_:)), tv)
        assert(!handled, "backspace on an empty last block is the text view's own deletion")
    }

    static func noteSizeIsOptional() {
        // The no-migration guarantee, same shape as the key-format one: a note written before
        // resizing existed must still decode, and say nothing about its size rather than 0x0.
        let old = #"{"text":"hi","dx":12,"dy":34}"#.data(using: .utf8)!
        guard let n = try? JSONDecoder().decode(Note.self, from: old) else {
            assert(false, "a pre-resize note should still decode")
            return
        }
        assert(n.w == nil && n.h == nil, "a missing size should decode as nil, not zero: \(n)")
        assert(n.font == nil, "a pre-font note should say nothing about its face: \(n)")
        assert(n.text == "hi" && n.dx == 12, "the rest of the note should survive: \(n)")

        let sized = Note(text: "hi", dx: 1, dy: 2, color: nil, w: 300, h: 240)
        let data = try! JSONEncoder().encode(sized)
        assert(try! JSONDecoder().decode(Note.self, from: data) == sized, "size should round-trip")
    }


    static func urlNormalization() {
        // Query and fragment are session noise; a note pinned to a page should survive them.
        assert(
            BrowserContainer.normalize("https://github.com/x/y?tab=readme#install")
                == "https://github.com/x/y", "should strip query and fragment")
        assert(
            BrowserContainer.normalize("https://x.com/a") == "https://x.com/a",
            "a clean URL should pass through untouched")

        // Anything unparseable is used as-is rather than crashing or collapsing to "".
        assert(BrowserContainer.normalize("notaurl") == "notaurl", "garbage should pass through")
        assert(BrowserContainer.normalize("") == "", "empty should pass through")
    }
}
