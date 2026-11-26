import AppKit
import Testing
@testable import swift_executable

@MainActor
struct NotePillTests {
    /// The pill's two shapes: a circle at rest, wider when hovered, and never wider than the
    /// narrowest note it has to sit in.
    @Test func geometry() {
        let closed = NotePill.pillClosedSize
        #expect(closed.width == closed.height, "closed, the pill should be a circle: \(closed)")
        let open = NotePill.pillOpenSize
        #expect(open.width > closed.width, "hovering should widen the pill")
        #expect(open.height == closed.height, "only the width moves, so the corner radius holds")
        #expect(
            open.width + NotePill.pillInset * 2 <= NotePreferences.shared.minSize.width,
            "the open pill should fit the smallest note: \(open.width)")

        // The picker's strip is cut to what the note can hold — inverting pillSize, so the two
        // can't drift apart. One dot is the floor: a picker with nothing in it is a dead end.
        #expect(NotePill.pillDots(fitting: 10) == 1, "a hopeless width should still offer one dot")
        for width in [100.0, 160.0, 220.0, 400.0] as [CGFloat] {
            let n = NotePill.pillDots(fitting: width)
            let fits = NotePill.pillSize(dots: n).width + NotePill.pillInset * 2 <= width
            #expect(fits, "\(n) dots should fit a \(width)pt note")
            #expect(
                NotePill.pillSize(dots: n + 1).width + NotePill.pillInset * 2 > width,
                "\(n) dots is short of what fits a \(width)pt note")
        }
        #expect(
            NotePill.pillDots(fitting: NotePreferences.shared.defaultSize.width)
                >= NotePreferences.shared.palette.count,
            "the preset palette should fit a default-sized note")
    }

    /// Each role opens onto its own dots and none of another role's; a reader has none to offer
    /// and never shows.
    @Test func roles() {
        let pill = NotePill(cardWidth: 300, cardHeight: 200, styler: NoteStyler(tintView: NSView()))
        func opened() -> [String] {
            pill.cardHovered(true)
            defer { pill.cardHovered(false); pill.reset() }
            guard !pill.view.isHidden else { return [] }
            return pill.view.subviews.filter { !$0.isHidden }
                .sorted { $0.frame.minX < $1.frame.minX }.compactMap { ($0 as? HoverButton)?.hoverTitle }
        }
        #expect(opened() == ["Delete note", "Font", "Colour"], "a note")
        pill.onOpenAll = {}
        #expect(opened() == ["Delete note", "Font", "Colour", "All notes"], "a note with all notes")
        pill.role = .dashboard
        #expect(opened() == ["What's New", "Settings", "Back to the note"], "the dashboard")
        pill.role = .reader
        #expect(opened().isEmpty, "a reader")
    }

    @Test func pinChoiceShowsItsLabelAfterOneSecondOfHover() async throws {
        _ = NSApplication.shared
        let card = NoteCard(size: NSSize(width: 220, height: 170))
        let pill = card.pill
        pill.setPinLevels([
            (0, "Pin to this app", "square.grid.2x2.fill"),
            (1, "Pin to this tab", "doc.fill"),
        ], current: 1)
        pill.cardHovered(true)
        let dots = pill.view.subviews.compactMap { $0 as? HoverButton }
        let pin = try #require(dots.first { $0.hoverTitle == "Change pin level" })
        pin.performClick(nil)
        let choice = try #require(pill.view.subviews.compactMap { $0 as? HoverButton }
            .first { $0.hoverTitle == "Pin to this tab" })
        let entered = try #require(NSEvent.enterExitEvent(
            with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        let subviews = card.view.subviews
        choice.mouseEntered(with: entered)
        try await Task.sleep(for: .milliseconds(500))
        #expect(card.view.subviews == subviews)
        try await Task.sleep(for: .milliseconds(650))
        let label = try #require(card.view.subviews.first { !subviews.contains($0) } as? NSVisualEffectView)
        #expect(label.material == pill.view.material)
        #expect(label.blendingMode == pill.view.blendingMode)
        #expect(label.frame.height == pill.view.frame.height)
        #expect(label.layer?.cornerRadius == pill.view.layer?.cornerRadius)
        pill.cardHovered(false)
        #expect(label.superview == nil)
    }

    /// Nothing at rest: the pill shows while the cursor is on the card, and goes when it leaves.
    @Test func showsOnlyWhileTheCardIsHovered() {
        let pill = NotePill(cardWidth: 300, cardHeight: 200, styler: NoteStyler(tintView: NSView()))
        #expect(pill.view.isHidden, "at rest")
        pill.cardHovered(true)
        #expect(!pill.view.isHidden, "on the card")
        pill.cardHovered(false)
        pill.reset()  // the closing animation hides it when it ends; reset is the same, at once
        #expect(pill.view.isHidden, "off the card")
    }

    /// Opened again before a close has finished, the pill keeps its dots: the close's ending
    /// must not hide what the reopening has just shown.
    @Test func reopenedBeforeTheCloseEndsKeepsItsDots() async throws {
        let pill = NotePill(cardWidth: 300, cardHeight: 200, styler: NoteStyler(tintView: NSView()))
        pill.cardHovered(true)
        pill.cardHovered(false)
        pill.cardHovered(true)
        try await Task.sleep(for: .milliseconds(700))  // every animation and its ending has run
        let shown = Set(pill.view.subviews.filter { !$0.isHidden }.compactMap { ($0 as? HoverButton)?.hoverTitle })
        #expect(!pill.view.isHidden && shown == ["Font", "Colour", "Delete note"], "shown: \(shown)")
    }

    /// The pill stays in the card's top-right corner however the card is resized while it opens
    /// and closes — the dashboard resized under the cursor walked it out of the card.
    @Test func staysInTheCornerThroughResizes() async throws {
        _ = NSApplication.shared
        let card = NoteCard(size: NSSize(width: 600, height: 400))
        let window = NSWindow(contentRect: card.view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = card.view
        for (i, width) in [560, 520, 480, 440, 400].enumerated() {
            card.pill.cardHovered(i % 2 == 0)
            window.setContentSize(NSSize(width: CGFloat(width), height: 400))
            try await Task.sleep(for: .milliseconds(60))  // mid-animation, as under a live resize
        }
        card.pill.cardHovered(true)
        try await Task.sleep(for: .milliseconds(700))
        let corner = NSPoint(x: card.view.bounds.maxX - NotePill.pillInset, y: card.view.bounds.maxY - NotePill.pillInset)
        let frame = card.pill.view.frame
        #expect(abs(frame.maxX - corner.x) < 0.5 && abs(frame.maxY - corner.y) < 0.5, "pill at \(frame), corner \(corner)")
    }

    /// Every symbol a dot wears must exist on this macOS, or the dot would be blank.
    @Test(arguments: [
        "rectangle.stack.fill", "arrow.up.forward.app.fill", "arrow.down.right.and.arrow.up.left",
        "gearshape.fill", "sparkles", "trash.fill",
    ])
    func symbolExists(_ name: String) {
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name) is not an SF Symbol here")
    }
}
