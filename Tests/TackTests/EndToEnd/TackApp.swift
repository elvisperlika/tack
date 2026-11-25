import AppKit
import Testing

/// The installed Tack, running: what the end-to-end tests open, hover and read.
@MainActor
struct TackApp {
    private let app: AXElement

    init() throws {
        let id = try #require(Bundle(path: "/Applications/Tack.app")?.bundleIdentifier, "Tack is not installed")
        let running = try #require(
            NSRunningApplication.runningApplications(withBundleIdentifier: id).first, "Tack is not running")
        try #require(AXIsProcessTrusted(), "these tests need the Accessibility permission")
        app = AXElement(raw: AXUIElementCreateApplication(running.processIdentifier))
        AXUIElementSetMessagingTimeout(app.raw, 1)  // a menu holds on to its press until it closes
    }

    /// Opens the dashboard the way a person does — the 📌 in the menu bar, then Open Tack — runs
    /// `body` with its window, and closes it again, cursor put back, whatever `body` did.
    /// The dashboard goes back to the width it opened at before it closes — it keeps the size it
    /// is closed at, and a test must not leave it changed.
    func withDashboard(_ body: @MainActor (AXElement) async throws -> Void) async throws {
        let home = Cursor.location
        let dashboard = try await openDashboard()
        let opened = dashboard.frame
        func tidy() async throws {
            if let opened, let now = dashboard.frame, abs(now.width - opened.width) > 2 {
                _ = try? await resize(dashboard, toWidth: opened.width)
            }
            try await close(dashboard)
            Cursor.move(to: home)
        }
        do {
            try await body(dashboard)
        } catch {
            try? await tidy()
            throw error
        }
        try await tidy()
    }

    /// Drags the dashboard's right edge until it is `width` wide. The edge is read again before
    /// each try: just after a resize it can be a point off, and a press off the edge grabs nothing.
    func resize(
        _ dashboard: AXElement, toWidth width: CGFloat, steps: Int = 30,
        between: @MainActor (CGPoint) async throws -> Void = { _ in }
    ) async throws -> CGRect {
        for _ in 0..<4 {
            let frame = try #require(dashboard.frame)
            if abs(frame.width - width) < 2 { return frame }
            let edge = CGPoint(x: frame.maxX - 1, y: frame.midY)
            try await Cursor.glide(to: edge)  // a hand rests on the edge before it presses
            try await Task.sleep(for: .milliseconds(150))
            try await Cursor.drag(from: edge, to: CGPoint(x: edge.x + width - frame.width, y: edge.y), steps: steps, between: between)
            try await EndToEnd.settle(1)
        }
        return try #require(dashboard.frame)
    }

    private func openDashboard() async throws -> AXElement {
        let bar = try #require(app.value(kAXExtrasMenuBarAttribute).map { AXElement(raw: $0 as! AXUIElement) })
        let pin = try #require(bar.children.first, "Tack's 📌 is not in the menu bar")
        pin.press()  // comes back once the menu is up, or times out while it stays open: either way it is
        try await EndToEnd.settle(0.4)
        let open = try #require(
            pin.descendants.first { $0.role == kAXMenuItemRole && $0.label.hasPrefix("Open Tack") }, "no Open Tack")
        open.press()
        try await EndToEnd.settle(1.2)  // the note grows into the dashboard
        let focused = try #require(app.value(kAXFocusedWindowAttribute), "no dashboard came up")
        return AXElement(raw: focused as! AXUIElement)
    }

    /// The dashboard's own way back — the pill's last dot, there once the cursor is on the strip.
    private func close(_ dashboard: AXElement) async throws {
        guard let frame = dashboard.frame else { return }
        try await Cursor.glide(to: Self.strip(of: frame))
        try await EndToEnd.settle()
        dashboard.descendants.first { $0.label == "Back to the note" }?.press()
        try await EndToEnd.settle(1)
    }

    /// A point on the dashboard's top strip, clear of its pill: hovering there shows the pill.
    static func strip(of frame: CGRect) -> CGPoint { CGPoint(x: frame.midX - 40, y: frame.minY + 14) }

    /// Every pill up in `window`: where it is, the dots in it, and the card it sits on.
    static func pills(in window: AXElement) -> [(frame: CGRect, dots: [String], card: CGRect?)] {
        window.descendants.filter { $0.role == kAXGroupRole && $0.label == "Note controls" }.compactMap { pill in
            let card = pill.value(kAXParentAttribute).flatMap { AXElement(raw: $0 as! AXUIElement).frame }
            return pill.frame.map { ($0, pill.descendants.filter { $0.role == kAXButtonRole }.map(\.label), card) }
        }
    }

    /// The notes on show in the dashboard: its cards, each a group named after where its note lives
    /// — not the dashboard's own card, which is the whole window, nor ones scrolled out of sight.
    static func notes(in dashboard: AXElement) -> [CGRect] {
        guard let page = dashboard.frame else { return [] }
        return dashboard.descendants
            .filter { $0.role == kAXGroupRole && $0.label != "Note controls" && !$0.label.isEmpty }
            .compactMap(\.frame)
            .filter { $0.width < page.width - 40 && page.insetBy(dx: 0, dy: 40).contains(CGPoint(x: $0.midX, y: $0.midY)) }
    }
}
