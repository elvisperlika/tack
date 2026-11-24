import CoreGraphics
import Testing
@testable import swift_executable

/// The placement rules on windows, notes and offsets of every size, including windows smaller
/// than the note and offsets far off-screen.
@MainActor
@Suite(Stress.enabled)
struct GeometryStressTests {
    private func size(_ rng: inout SeededGenerator, upTo max: Double) -> CGSize {
        CGSize(width: rng.halfPoints(in: 1...max), height: rng.halfPoints(in: 1...max))
    }

    @Test func clampKeepsTheNoteInsideItsWindow() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let note = size(&rng, upTo: 3000), window = size(&rng, upTo: 5000)
            let c = Coord.clamp(dx: rng.halfPoints(), dy: rng.halfPoints(), note: note, window: window)
            let room = (x: max(0, window.width - note.width), y: max(0, window.height - note.height))
            try #require((0...room.x).contains(c.dx) && (0...room.y).contains(c.dy), "\(Stress.at(run)): \(c) for \(note) in \(window)")
        }
    }

    @Test func fitNeverOutgrowsTheWindowOrTheWish() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let desired = size(&rng, upTo: 3000), window = size(&rng, upTo: 5000)
            let f = Coord.fit(desired: desired, window: window)
            try #require(
                f.width <= window.width && f.height <= window.height && f.width <= desired.width && f.height <= desired.height,
                "\(Stress.at(run)): \(f) for \(desired) in \(window)")
        }
    }

    @Test func centredNoteSitsInsideTheWindow() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let note = size(&rng, upTo: 3000), window = size(&rng, upTo: 5000)
            let c = Coord.center(note: note, window: window)
            let shown = Coord.fit(desired: note, window: window)
            try #require(
                c.dx >= 0 && c.dy >= 0 && c.dx + shown.width <= window.width && c.dy + shown.height <= window.height,
                "\(Stress.at(run)): \(c) for \(note) in \(window)")
        }
    }

    @Test func resizeStaysInsideTheWindow() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let note = size(&rng, upTo: 6000), window = size(&rng, upTo: 5000)
            let r = Coord.contain(dx: rng.halfPoints(), dy: rng.halfPoints(), note: note, window: window)
            try #require(
                r.dx >= 0 && r.dy >= 0 && r.size.width >= 0 && r.size.height >= 0
                    && r.dx + r.size.width <= window.width && r.dy + r.size.height <= window.height,
                "\(Stress.at(run)): \(r) for \(note) in \(window)")
        }
    }

    /// A drag recomputes the offset from the frame on every move: any drift would walk the note away.
    @Test func flipRoundTripsExactly() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let left = rng.halfPoints(), top = rng.halfPoints(), dx = rng.halfPoints(), dy = rng.halfPoints()
            let primary = rng.halfPoints(in: 1...10_000)
            let p = Coord.cocoaTopLeft(finderLeft: left, finderTop: top, dx: dx, dy: dy, primaryHeight: primary)
            let back = Coord.offsets(
                noteMinX: Double(p.x), noteCocoaMaxY: Double(p.y), finderLeft: left, finderTop: top, primaryHeight: primary)
            try #require(back.dx == dx && back.dy == dy, "\(Stress.at(run)): (\(dx), \(dy)) came back as \(back)")
        }
    }
}
