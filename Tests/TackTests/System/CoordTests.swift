import CoreGraphics
import Testing
@testable import swift_executable

@MainActor
struct CoordTests {
    @Test func flip() {
        // primary height 1000, window top-left (100,50), offset (20,40) -> note TL (120,90) -> Cocoa y 910
        let p = Coord.cocoaTopLeft(finderLeft: 100, finderTop: 50, dx: 20, dy: 40, primaryHeight: 1000)
        #expect(p.x == 120 && p.y == 910, "coord flip wrong: \(p)")

        // The round trip: offsets() must be cocoaTopLeft()'s exact inverse, or a drag would
        // shift the note by the drift every time the delegate recomputes dx/dy.
        // cocoaTopLeft returns the note's top-left in Cocoa coords, which is the frame's maxY.
        let back = Coord.offsets(
            noteMinX: Double(p.x), noteCocoaMaxY: Double(p.y),
            finderLeft: 100, finderTop: 50, primaryHeight: 1000)
        #expect(back.dx == 20 && back.dy == 40, "flip round trip drifted: \(back)")
    }

    @Test func fitToWindow() {
        let note = CGSize(width: 220, height: 170)

        // Window bigger than the note -> shown at its desired size.
        var f = Coord.fit(desired: note, window: CGSize(width: 800, height: 600))
        #expect(f == note, "a big window should not shrink the note: \(f)")

        // Window narrower and shorter than the note -> capped to the window, per axis.
        f = Coord.fit(desired: note, window: CGSize(width: 100, height: 90))
        #expect(f == CGSize(width: 100, height: 90), "note must never exceed the window: \(f)")

        // Only one axis too small -> only that axis is capped.
        f = Coord.fit(desired: note, window: CGSize(width: 100, height: 600))
        #expect(f == CGSize(width: 100, height: 170), "only the tight axis should cap: \(f)")
    }

    @Test func clampToWindow() {
        let note = CGSize(width: 220, height: 170)
        let win = CGSize(width: 800, height: 600)

        // already inside -> untouched
        var c = Coord.clamp(dx: 100, dy: 50, note: note, window: win)
        #expect(c.dx == 100 && c.dy == 50, "inside should not move: \(c)")

        // past the right/bottom edge -> pulled back so the note's far edge sits on the border
        c = Coord.clamp(dx: 999, dy: 999, note: note, window: win)
        #expect(c.dx == 580 && c.dy == 430, "should clamp to bottom-right: \(c)")

        // past the left/top edge -> pinned to the corner
        c = Coord.clamp(dx: -50, dy: -50, note: note, window: win)
        #expect(c.dx == 0 && c.dy == 0, "should clamp to top-left: \(c)")

        // window smaller than the note -> corner, never a negative offset
        c = Coord.clamp(dx: 30, dy: 30, note: note, window: CGSize(width: 100, height: 100))
        #expect(c.dx == 0 && c.dy == 0, "tiny window should pin to corner: \(c)")
    }

    @Test func containResize() {
        let window = CGSize(width: 500, height: 400)
        // Right edge pushed past the border: cut there, left edge (dx) stays put.
        let right = Coord.contain(dx: 100, dy: 10, note: CGSize(width: 480, height: 50), window: window)
        #expect(right.dx == 100 && right.size.width == 400, "right edge should stop at the border")
        // Top edge pushed above it: cut there, the bottom edge keeps its place (dy + height).
        let top = Coord.contain(dx: 10, dy: -30, note: CGSize(width: 50, height: 120), window: window)
        #expect(top.dy == 0 && top.size.height == 90, "top edge should stop at the border")
        // Inside the window: untouched.
        let inside = Coord.contain(dx: 10, dy: 10, note: CGSize(width: 50, height: 60), window: window)
        #expect(
            inside.dx == 10 && inside.dy == 10 && inside.size == CGSize(width: 50, height: 60),
            "a resize that fits should be left alone")
    }

    @Test func centerNewNote() {
        let c = Coord.center(note: CGSize(width: 220, height: 170), window: CGSize(width: 500, height: 400))
        #expect(c.dx == 140 && c.dy == 115, "a new note should start centred")
        // A window smaller than the note: it fills it, so there is nothing left to centre.
        let tight = Coord.center(note: CGSize(width: 220, height: 170), window: CGSize(width: 100, height: 100))
        #expect(tight.dx == 0 && tight.dy == 0, "a note capped by the window sits at its top-left")
    }
}
