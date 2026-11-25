import AppKit

/// A button that reports pointer entry and exit even while Tack is not the active app, and
/// swells under the cursor — every dot in the pill does, so each one reads as pressable.
class HoverButton: NSButton {
    var onHover: ((Bool) -> Void)?
    /// How much it swells: plenty for an 18pt dot, too much for anything wider.
    var hoverScale: CGFloat = 1.2 { didSet { renderFace() } }

    /// The dot's picture, on a layer of our own rendered for the swollen size. AppKit draws a
    /// button's image at its resting size, so the swell stretched those pixels: a flat colour hid
    /// it, a glyph's thin strokes went soft. Drawn bigger and shown smaller, it stays sharp.
    private let face = CALayer()
    override var image: NSImage? {
        get { faceImage }
        set { faceImage = newValue; renderFace() }
    }
    private var faceImage: NSImage?

    private func renderFace() {
        let wanted = (window?.backingScaleFactor ?? 2) * max(1, hoverScale)
        // Whole pixels: at 2.4× an 18pt dot is 43.2px, drawn from one corner of a 44px bitmap and
        // so half a pixel off its centre, which the swell made plain. The scale that fills the
        // bitmap exactly keeps the dot in the middle. Every dot is square, so one side decides.
        let side = faceImage?.size.width ?? 0
        let scale = side > 0 ? (side * wanted).rounded(.up) / side : wanted
        CATransaction.begin()
        CATransaction.setDisableActions(true)  // a sublayer animates every change by default
        face.contentsScale = scale
        face.contents = faceImage.flatMap { image in
            var rect = NSRect(origin: .zero, size: image.size)
            return image.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
        }
        face.contentsGravity = .resizeAspect
        face.frame = bounds
        CATransaction.commit()
    }

    // Layer-backed from the start: a layer made on the first hover misses that hover's animation.
    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        wantsLayer = true
        if face.superlayer == nil { layer?.addSublayer(face) }
        renderFace()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        renderFace()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        renderFace()
    }

    private var swollen = false

    private func swell(_ inside: Bool) {
        swollen = inside
        guard let layer else { return }
        // Scaled about the centre: AppKit pins a view layer's anchor to its bottom-left corner,
        // so a bare scale grew the dot up and to the right. Shift, scale, shift back instead.
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        var target = CATransform3DIdentity
        if inside {
            target = CATransform3DTranslate(target, c.x, c.y, 0)
            target = CATransform3DScale(target, hoverScale, hoverScale, 1)
            target = CATransform3DTranslate(target, -c.x, -c.y, 0)
        }
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = layer.presentation()?.transform ?? layer.transform
        animation.toValue = target
        animation.duration = 0.14
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(animation, forKey: "hoverScale")
        layer.transform = target
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self))
        // A rebuilt area drops the exit of one the cursor already left: unswell if it's gone.
        if swollen, let window, !bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) {
            swell(false)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        swell(true)
        onHover?(true)
    }
    override func mouseExited(with event: NSEvent) {
        swell(false)
        onHover?(false)
    }
    // A dot hidden mid-hover gets no exit event; shown again it must not come back swollen.
    override func viewDidHide() {
        super.viewDidHide()
        layer?.removeAnimation(forKey: "hoverScale")
        layer?.transform = CATransform3DIdentity
        swollen = false
    }
}

/// The control pill, which is a bare glass dot until the cursor reaches it. `.activeAlways`
/// because Tack is an agent: the note is almost never in the active app, and the default
/// `.activeInKeyWindow` would only track after a click. `.inVisibleRect` re-fits the area to
/// the bounds for free, which matters because those bounds are exactly what hovering changes.
final class HoverPill: NSVisualEffectView {
    var onHover: ((Bool) -> Void)?

    // Cursor rects only apply in the key window, and Tack is rarely active: this one covers
    // the pill after a click into the note; the tracking area below covers every other time.
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    // Added once and never rebuilt: `.inVisibleRect` already follows the bounds as the pill
    // grows and shrinks. Rebuilt on every frame of that animation, the area reported entries
    // and exits the cursor never made, so a quick pass in and out left the pill closed under it.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard trackingAreas.isEmpty else { return }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self))
    }

    // Without this the app underneath keeps its cursor over the pill — Preview's I-beam, say.
    // Re-set on every move too: the cursor can enter from the card's text, still an I-beam.
    // And a move over the pill counts as hovering it: a click that closes the pill under a still
    // cursor (one on its glass, which falls through to the card) must not leave it shut until
    // the cursor goes out and comes back.
    override func mouseMoved(with event: NSEvent) {
        NSCursor.arrow.set()
        onHover?(true)
    }
    override func mouseEntered(with event: NSEvent) {
        NSCursor.arrow.set()
        onHover?(true)
    }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

/// One face in the font picker, wearing its own "T".
final class FontChoiceButton: HoverButton {
    var face = NoteFont.sans
}

/// A palette swatch button that carries its hex value.
final class ColorSwatchButton: HoverButton {
    var hex = ""
}
