import AppKit
import Testing
@testable import swift_executable

@MainActor
struct HoverButtonTests {
    @Test func pointerPositionZoomsButtonsWithoutMouseEvents() throws {
        let pill = HoverPill(frame: NSRect(x: 0, y: 0, width: 60, height: 24))
        let first = HoverButton(frame: NSRect(x: 5, y: 3, width: 18, height: 18))
        let second = HoverButton(frame: NSRect(x: 28, y: 3, width: 18, height: 18))
        pill.addSubview(first)
        pill.addSubview(second)
        let firstLayer = try #require(first.layer)
        let secondLayer = try #require(second.layer)

        pill.refreshButtonHover(at: NSPoint(x: 14, y: 12))
        #expect(firstLayer.transform.m11 > 1)
        #expect(secondLayer.transform.m11 == 1)

        pill.refreshButtonHover(at: NSPoint(x: 37, y: 12))
        #expect(firstLayer.transform.m11 == 1)
        #expect(secondLayer.transform.m11 > 1)

        pill.refreshButtonHover(at: nil)
        #expect(secondLayer.transform.m11 == 1)
    }

    @Test func dotIsDrawnForItsDisplayedSize() throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.borderless],
            backing: .buffered, defer: false)
        let dot = HoverButton(frame: NSRect(x: 0, y: 0, width: 18, height: 18))
        dot.image = NotePill.symbolDot("gearshape.fill")
        window.contentView?.addSubview(dot)
        func renderedFace() throws -> CGImage {
            let contents = try #require(dot.layer?.sublayers?.lazy.compactMap(\.contents).first)
            try #require(CFGetTypeID(contents as CFTypeRef) == CGImage.typeID, "the picture is a bitmap")
            return contents as! CGImage
        }
        let restingPixels = Int(18 * window.backingScaleFactor)
        #expect(try renderedFace().width == restingPixels)

        let entered = try #require(NSEvent.enterExitEvent(
            with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        dot.mouseEntered(with: entered)
        let image = try renderedFace()
        let displayedPixels = CGFloat(restingPixels) * (dot.layer?.transform.m11 ?? 1)
        #expect(displayedPixels > CGFloat(restingPixels))
        #expect(abs(CGFloat(image.width) - displayedPixels) < 0.01)
        #expect((image.width - restingPixels).isMultiple(of: 2))

        // Moving both edges by the same pixel count keeps the expanded face centred.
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
