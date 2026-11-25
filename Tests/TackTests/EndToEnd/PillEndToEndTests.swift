import AppKit
import Testing
@testable import swift_executable

/// The pill on the real dashboard, driven with the real cursor: it shows only while the cursor is
/// on its card, sits in the card's top-right corner, and is never up without its dots — however
/// the cursor comes and goes and however the dashboard is resized.
@MainActor
@Suite(EndToEnd.enabled, .serialized)
struct PillEndToEndTests {
    private let tack: TackApp

    init() throws { tack = try TackApp() }

    /// The dashboard's own pill — the one with the way back — if it is up.
    private func dashboardPill(_ dashboard: AXElement) -> (frame: CGRect, dots: [String], card: CGRect?)? {
        TackApp.pills(in: dashboard).first { $0.dots.contains("Back to the note") }
    }

    /// Where a pill belongs: `pillInset` in from its card's top-right corner.
    private func inCorner(_ pill: CGRect, of card: CGRect) -> Bool {
        abs(pill.maxX - (card.maxX - NotePill.pillInset)) <= 2 && abs(pill.minY - (card.minY + NotePill.pillInset)) <= 2
    }

    /// A point just off the dashboard, on whichever side has room.
    private func beside(_ frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX > 60 ? frame.minX - 30 : frame.maxX + 30, y: frame.midY)
    }

    @Test func dashboardPillShowsOnlyOnHoverInItsCorner() async throws {
        try await tack.withDashboard { dashboard in
            let frame = try #require(dashboard.frame)
            try await Cursor.glide(to: beside(frame))
            try await EndToEnd.settle()
            #expect(dashboardPill(dashboard) == nil, "up with the cursor off the dashboard")

            try await Cursor.glide(to: TackApp.strip(of: frame))
            try await EndToEnd.settle()
            let pill = try #require(dashboardPill(dashboard), "not up with the cursor on the strip")
            #expect(pill.dots == ["What's New", "Settings", "Back to the note"])
            #expect(inCorner(pill.frame, of: frame), "pill at \(pill.frame), dashboard at \(frame)")
        }
    }

    /// Dragged by its right edge, out and back, the dashboard keeps its pill in its top-right
    /// corner — at every step of the drag, with the cursor on the very edge, and after it — and no
    /// pill in it is ever up without its dots.
    @Test func dashboardPillStaysInItsCornerWhileResized() async throws {
        try await tack.withDashboard { dashboard in
            let start = try #require(dashboard.frame)
            let screen = try #require(NSScreen.screens.first { $0.frame.minX <= start.midX && start.midX <= $0.frame.maxX })
            let room = min(300, screen.frame.maxX - start.maxX - 20)
            try #require(room > 120, "no room on screen to widen the dashboard: \(start)")

            var problems: [String] = []
            @MainActor func check(_ moment: String) {
                guard let window = dashboard.frame else { return }
                for pill in TackApp.pills(in: dashboard) where pill.dots.isEmpty {
                    problems.append("\(moment): a pill up with no dots at \(pill.frame)")
                }
                if let pill = dashboardPill(dashboard), !inCorner(pill.frame, of: window) {
                    problems.append("\(moment): pill at \(pill.frame), dashboard at \(window)")
                }
            }

            let wide = try await tack.resize(dashboard, toWidth: start.width + room) { _ in check("widening") }
            check("widened")
            #expect(wide.width > start.width + 100, "the drag did not resize the dashboard: \(start) → \(wide)")
            let back = try await tack.resize(dashboard, toWidth: start.width) { _ in check("narrowing") }
            check("narrowed")
            #expect(abs(back.width - start.width) < 4, "the dashboard did not go back to its width: \(start) → \(back)")

            try await Cursor.glide(to: TackApp.strip(of: try #require(dashboard.frame)))
            try await EndToEnd.settle()
            check("hovered after")
            #expect(dashboardPill(dashboard) != nil, "no pill on the strip after the resize")
            #expect(problems.isEmpty, "\(problems.count) problems:\n\(problems.prefix(6).joined(separator: "\n"))")
        }
    }

    /// A rough resize, the way a quick hand does it: the drag starts the moment the cursor
    /// arrives, and zigzags off the bottom of the dashboard and back in big jerks, so the pill
    /// opens and closes while the dashboard changes size under it. It ends in its corner.
    @Test func dashboardPillSurvivesARoughResize() async throws {
        try await tack.withDashboard { dashboard in
            let start = try #require(dashboard.frame)
            let screen = try #require(NSScreen.screens.first { $0.frame.minX <= start.midX && start.midX <= $0.frame.maxX })
            let room = min(240, screen.frame.maxX - start.maxX - 20)
            try #require(room > 120, "no room on screen to widen the dashboard: \(start)")
            try await Cursor.glide(to: beside(start))
            try await EndToEnd.settle()

            let edge = CGPoint(x: start.maxX - 1, y: start.midY)
            Cursor.move(to: edge)  // no pause: the pill is still opening when the drag begins
            var misplaced: [String] = []
            for (from, to) in [(edge.x, edge.x + room), (edge.x + room, edge.x)] {
                try await Cursor.drag(from: CGPoint(x: from, y: edge.y), to: CGPoint(x: to, y: edge.y), steps: 8) { point in
                    // Off the bottom and back, every other jerk.
                    Cursor.dragged(to: CGPoint(x: point.x, y: start.maxY + 40))
                    try await Task.sleep(for: .milliseconds(15))
                    Cursor.dragged(to: point)
                    if let window = dashboard.frame, let pill = dashboardPill(dashboard), !inCorner(pill.frame, of: window) {
                        misplaced.append("pill at \(pill.frame), dashboard at \(window)")
                    }
                }
                try await EndToEnd.settle(0.3)
            }
            try await Cursor.glide(to: TackApp.strip(of: try #require(dashboard.frame)))
            try await EndToEnd.settle()
            let window = try #require(dashboard.frame)
            let pill = try #require(dashboardPill(dashboard), "no pill on the strip after the resize")
            #expect(inCorner(pill.frame, of: window), "pill at \(pill.frame), dashboard at \(window)")
            #expect(misplaced.isEmpty, "\(misplaced.count) times out of its corner: \(misplaced.prefix(4))")
        }
    }

    /// Moving over the notes keeps the dashboard's own pill up; the note under the cursor shows
    /// its pill, full and in its corner, and no other note shows one.
    @Test func dashboardPillStaysWhileHoveringNotes() async throws {
        try await tack.withDashboard { dashboard in
            let frame = try #require(dashboard.frame)
            let notes = TackApp.notes(in: dashboard)
            try #require(!notes.isEmpty, "the dashboard shows no notes to hover")
            try await Cursor.glide(to: TackApp.strip(of: frame))
            try await EndToEnd.settle()

            for note in notes.prefix(4) {
                try await Cursor.glide(to: CGPoint(x: note.midX, y: note.midY))
                try await EndToEnd.settle()
                #expect(dashboardPill(dashboard) != nil, "the dashboard's pill went with the cursor on a note")
                let notePills = TackApp.pills(in: dashboard).filter { !$0.dots.contains("Back to the note") }
                try #require(notePills.count == 1, "\(notePills.count) note pills up: \(notePills)")
                #expect(notePills[0].dots.contains("Font") && notePills[0].dots.contains("Delete note"), "dots: \(notePills[0].dots)")
                #expect(notePills[0].card == note, "the pill up is not on the note under the cursor")
                #expect(inCorner(notePills[0].frame, of: note), "pill at \(notePills[0].frame), note at \(note)")
            }
        }
    }

    /// On and off a note faster than its pill animates — the way a resize slides notes under a
    /// still cursor — and no pill is ever left up without its dots.
    @Test func dartingNeverLeavesAnEmptyPill() async throws {
        try await tack.withDashboard { dashboard in
            let frame = try #require(dashboard.frame)
            let note = try #require(TackApp.notes(in: dashboard).first, "the dashboard shows no notes to hover")
            let on = CGPoint(x: note.midX, y: note.midY), off = TackApp.strip(of: frame)
            var rng = Stress.generator()
            for _ in 0..<16 {
                Cursor.move(to: on)
                try await Task.sleep(for: .milliseconds(Int.random(in: 20...200, using: &rng)))
                Cursor.move(to: off)
                try await Task.sleep(for: .milliseconds(Int.random(in: 20...200, using: &rng)))
            }
            Cursor.move(to: on)
            try await EndToEnd.settle(0.8)
            let pills = TackApp.pills(in: dashboard)
            #expect(pills.allSatisfy { !$0.dots.isEmpty }, "a pill up with no dots (\(Stress.at(0))): \(pills)")
            #expect(pills.contains { $0.dots.contains("Font") }, "the note under the cursor shows no pill: \(pills)")
        }
    }
}
