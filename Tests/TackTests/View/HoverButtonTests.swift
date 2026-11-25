import AppKit
import Testing
@testable import swift_executable

@MainActor
struct HoverButtonTests {
    /// A dot's picture is drawn for the size it swells to, so the swell shrinks it back at rest
    /// instead of stretching its pixels under the cursor — which blurred every glyph.
    @Test func dotIsDrawnForItsSwollenSize() throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.borderless],
            backing: .buffered, defer: false)
        let dot = HoverButton(frame: NSRect(x: 0, y: 0, width: 18, height: 18))
        dot.image = NotePill.symbolDot("gearshape.fill")
        window.contentView?.addSubview(dot)
        let contents = try #require(dot.layer?.sublayers?.lazy.compactMap(\.contents).first)
        try #require(CFGetTypeID(contents as CFTypeRef) == CGImage.typeID, "the picture is a bitmap")
        let pixels = CGFloat((contents as! CGImage).width)
        #expect(pixels >= (18 * window.backingScaleFactor * dot.hoverScale).rounded(.down), "\(pixels) px for an 18pt dot")

        // And it sits in the middle of that bitmap: drawn at 2.4x, the 43.2px dot started in one
        // corner of a 44px bitmap, half a pixel off centre, which the swell made plain.
        let image = contents as! CGImage
        let (w, h) = (image.width, image.height)
        var alpha = [UInt8](repeating: 0, count: w * h * 4)
        let context = try #require(CGContext(
            data: &alpha, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let drawn = (0..<w * h).filter { alpha[$0 * 4 + 3] > 8 }
        let xs = drawn.map { $0 % w }, ys = drawn.map { $0 / w }
        let margins = (left: xs.min()!, right: w - 1 - xs.max()!, top: ys.min()!, bottom: h - 1 - ys.max()!)
        #expect(margins.left == margins.right && margins.top == margins.bottom, "off centre: \(margins)")
    }
}
