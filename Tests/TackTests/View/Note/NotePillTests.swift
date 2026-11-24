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

    /// Each role opens onto its own dots and none of another role's.
    @Test func roles() {
        let pill = NotePill(cardWidth: 300, cardHeight: 200, styler: NoteStyler(tintView: NSView()))
        func opened() -> Set<String> {
            pill.view.onHover?(true)
            defer { pill.reset() }
            return Set(pill.view.subviews.filter { !$0.isHidden }.compactMap(\.toolTip))
        }
        #expect(opened() == ["Font", "Colour", "Delete note"], "a note")
        pill.onOpenAll = {}
        #expect(opened() == ["Font", "Colour", "All notes", "Delete note"], "a note with all notes")
        pill.role = .dashboard
        #expect(opened() == ["What's New", "Settings", "Back to the note"], "the dashboard")
        pill.onUp = {}
        pill.role = .reader
        #expect(opened() == ["Previous note"], "a reader with only a note above")
    }

    /// Every symbol a dot wears must exist on this macOS, or the dot would be blank.
    @Test(arguments: [
        "rectangle.stack.fill", "arrow.up.forward.app.fill", "arrow.down.right.and.arrow.up.left",
        "gearshape.fill", "sparkles", "arrow.up", "arrow.down", "trash.fill",
    ])
    func symbolExists(_ name: String) {
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name) is not an SF Symbol here")
    }
}
