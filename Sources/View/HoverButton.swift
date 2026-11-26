import AppKit

/// A button that reports pointer entry and exit even while Tack is not the active app, and
/// swells under the cursor — every dot in the pill does, so each one reads as pressable.
class HoverButton: NSButton {
    var onHover: ((Bool) -> Void)?
    /// How much it swells: plenty for an 18pt dot, too much for anything wider.
    var hoverScale: CGFloat = 1.2 { didSet { renderFace() } }

    /// Draw the face for its displayed size to avoid filtering the glyph twice.
    private let face = CALayer()
    override var image: NSImage? {
        get { faceImage }
        set { faceImage = newValue; renderFace() }
    }
    private var faceImage: NSImage?

    private var backingScale: CGFloat { window?.backingScaleFactor ?? 2 }
    private var squareSide: CGFloat? {
        guard let size = faceImage?.size, size.width == size.height, size.width > 0 else { return nil }
        return size.width
    }

    private var displayedHoverScale: CGFloat {
        guard let squareSide else { return hoverScale }
        let pixels = squareSide * backingScale
        // Grow by whole pixels on both sides of the centre.
        return (pixels * (hoverScale - 1) / 2).rounded(.up) * 2 / pixels + 1
    }

    private func renderFace() {
        let scale = squareSide == nil
            ? (backingScale * max(1, hoverScale)).rounded(.up)
            : backingScale * (swollen ? displayedHoverScale : 1)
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
        if inside { renderFace() }
        // Scaled about the centre: AppKit pins a view layer's anchor to its bottom-left corner,
        // so a bare scale grew the dot up and to the right. Shift, scale, shift back instead.
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        var target = CATransform3DIdentity
        if inside {
            target = CATransform3DTranslate(target, c.x, c.y, 0)
            target = CATransform3DScale(target, displayedHoverScale, displayedHoverScale, 1)
            target = CATransform3DTranslate(target, -c.x, -c.y, 0)
        }
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = layer.presentation()?.transform ?? layer.transform
        animation.toValue = target
        animation.duration = 0.14
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if !inside {
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, !swollen else { return }
                renderFace()
            }
        }
        layer.add(animation, forKey: "hoverScale")
        layer.transform = target
        CATransaction.commit()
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
        renderFace()
    }
}

/// The control pill's glass, which keeps the arrow cursor over itself. Whether it shows is the
/// card's business: it appears while the cursor is on the card. `.activeAlways` because Tack is
/// an agent: the note is almost never in the active app, and the default `.activeInKeyWindow`
/// would only track after a click. `.inVisibleRect` re-fits the area to the bounds for free,
/// which matters because those bounds are exactly what opening changes.
final class HoverPill: NSVisualEffectView {
    /// The card it sits on changed size.
    var onCardResize: (() -> Void)?

    override func resize(withOldSuperviewSize oldSize: NSSize) {
        super.resize(withOldSuperviewSize: oldSize)
        onCardResize?()
    }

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
    override func mouseMoved(with event: NSEvent) { NSCursor.arrow.set() }
    override func mouseEntered(with event: NSEvent) { NSCursor.arrow.set() }
}

/// One face in the font picker, wearing its own "T".
final class FontChoiceButton: HoverButton {
    var face = NoteFont.sans
}

/// A palette swatch button that carries its hex value.
final class ColorSwatchButton: HoverButton {
    var hex = ""
}
