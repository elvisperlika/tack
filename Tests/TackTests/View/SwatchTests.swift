import AppKit
import Testing
@testable import swift_executable

@MainActor
struct SwatchTests {
    @Test func hexRoundTrip() {
        #expect(Swatch.hex(from: Swatch.color(fromHex: "FFEB73")) == "FFEB73", "hex round-trip failed")
        #expect(Swatch.hex(from: Swatch.color(fromHex: "bad")) == Swatch.defaultHex, "bad hex should fall back to default")
    }

    @Test func inkIsWhatIsDrawn() {
        let square = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { _ in
            NSColor.black.setFill()
            NSRect(x: 2, y: 3, width: 4, height: 5).fill()
            return true
        }
        #expect(square.inkBounds == NSRect(x: 2, y: 3, width: 4, height: 5), "ink is what is drawn: \(square.inkBounds)")
    }

    /// Every glyph a pill dot wears — the "T" of each face and each SF Symbol — must sit in the
    /// middle of its dot by what is actually drawn, not by its padded box.
    @Test func glyphsAreInkCentred() {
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
            #expect(off <= 0.25, "\(name) is \(off)pt off-centre in its dot: \(ink)")
        }
    }
}
