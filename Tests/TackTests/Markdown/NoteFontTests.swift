import AppKit
import Testing
@testable import swift_executable

@MainActor
struct NoteFontTests {
    @Test func faces() {
        #expect(NoteFont(rawValue: "wat") == nil, "an unknown face falls back to the default")
        // Distinct faces, or the font picker would offer three identical choices.
        let faces = Set(NoteFont.allCases.map { $0.font(ofSize: 14).fontName })
        #expect(faces.count == NoteFont.allCases.count, "the three faces should differ: \(faces)")
        // Every choice is the same circle, whatever the face measures — the picker's strip is
        // laid out on that assumption.
        for face in NoteFont.allCases {
            let dot = face.dotImage(size: 16).size
            #expect(dot.width == dot.height, "\(face)'s dot should stay a circle: \(dot)")
        }
    }

    @Test(arguments: NoteFont.allCases)
    func glyphStaysCentredAtRestAndOnHover(_ face: NoteFont) throws {
        let image = face.dotImage(size: 18)
        for pixels in [18, 22, 36, 44] {
            let scale = CGFloat(pixels) / image.size.width
            var rect = NSRect(origin: .zero, size: image.size)
            let bitmap = try #require(image.cgImage(
                forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)]))
            let rep = NSBitmapImageRep(cgImage: bitmap)
            // The middle of the dot contains the dark T on white, clear of the outline.
            let margin = Int((3 * scale).rounded())
            let interior = margin..<(pixels - margin)
            let ink = interior.flatMap { y in
                interior.compactMap { x -> (x: Int, y: Int)? in
                    guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                        color.redComponent < 0.75, color.alphaComponent > 0.75
                    else { return nil }
                    return (x, y)
                }
            }
            for axis in [ink.map(\.x), ink.map(\.y)] {
                let first = try #require(axis.min())
                let last = try #require(axis.max())
                #expect(abs(first + last + 1 - pixels) <= 1, "\(face) at \(pixels) px")
            }
        }
    }
}
