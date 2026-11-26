import AppKit

/// A button that reports pointer entry and exit even while Tack is not the active app, and
/// swells under the cursor — every dot in the pill does, so each one reads as pressable.
class HoverButton: NSButton {
    var onHover: ((Bool) -> Void)?
    var hoverTitle: String? { didSet { (superview as? HoverPill)?.updateHoverLabel() } }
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
            setHovered(false)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true)
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(false)
    }

    func setHovered(_ inside: Bool) {
        guard swollen != inside else { return }
        swell(inside)
        (superview as? HoverPill)?.hover(self, inside: inside)
        onHover?(inside)
    }
    // A dot hidden mid-hover gets no exit event; shown again it must not come back swollen.
    override func viewDidHide() {
        super.viewDidHide()
        layer?.removeAnimation(forKey: "hoverScale")
        layer?.transform = CATransform3DIdentity
        swollen = false
        renderFace()
        (superview as? HoverPill)?.hover(self, inside: false)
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

    private weak var hoveredButton: HoverButton?
    private var hoverLabelTimer: Timer?
    private lazy var hoverLabel: PillHoverLabel = {
        let label = PillHoverLabel(frame: NSRect(x: 0, y: 0, width: 0, height: bounds.height))
        Self.applyGlassStyle(to: label)
        return label
    }()

    static func applyGlassStyle(to surface: NSVisualEffectView) {
        surface.material = .popover
        surface.blendingMode = .withinWindow
        surface.state = .active
        surface.appearance = NSAppearance(named: .aqua)
        surface.wantsLayer = true
        surface.layer?.cornerRadius = surface.bounds.height / 2
        surface.layer?.masksToBounds = true  // rounds the blur; within-window blending is layer-drawn
        surface.layer?.borderColor = NSColor.black.withAlphaComponent(0.08).cgColor
        surface.layer?.borderWidth = 1
    }

    static let openingDuration: TimeInterval = 0.3

    static func animateCapsule(
        animated: Bool = true, _ changes: () -> Void, completionHandler: (() -> Void)? = nil
    ) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = animated ? openingDuration : 0
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            changes()
        }, completionHandler: completionHandler)
    }

    /// Reconcile button hover when the floating note receives no tracking events.
    func refreshButtonHover(at cursor: NSPoint?) {
        let point = cursor.flatMap { !isHidden && visibleRect.contains($0) ? $0 : nil }
        for case let button as HoverButton in subviews {
            button.setHovered(!button.isHidden && point.map { button.frame.contains($0) } == true)
        }
    }

    func hover(_ button: HoverButton, inside: Bool) {
        if inside {
            guard hoveredButton !== button else { return }
            hideHoverLabel()
            hoveredButton = button
            hoverLabelTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
                self?.hoverLabelTimer = nil
                self?.updateHoverLabel()
            }
        } else if hoveredButton === button {
            hideHoverLabel()
        }
    }

    func updateHoverLabel() {
        guard hoverLabelTimer == nil, let card = superview, let button = hoveredButton,
            button.superview === self, let title = button.hoverTitle else {
            hoverLabel.removeFromSuperview()
            return
        }
        let size = hoverLabel.setTitle(title)
        let anchor = button.convert(button.bounds, to: card)
        let x = min(max(anchor.midX - size.width / 2, card.bounds.minX + 6), card.bounds.maxX - size.width - 6)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hoverLabel.frame = NSRect(x: x.rounded(), y: frame.minY - size.height - 4, width: size.width, height: size.height)
        CATransaction.commit()
        guard hoverLabel.superview !== card else { return }
        card.addSubview(hoverLabel, positioned: .above, relativeTo: self)
        hoverLabel.animateEntrance()
    }

    func hideHoverLabel() {
        hoverLabelTimer?.invalidate()
        hoverLabelTimer = nil
        hoveredButton = nil
        hoverLabel.removeFromSuperview()
    }

    override func viewDidHide() {
        super.viewDidHide()
        hideHoverLabel()
    }

    override func resize(withOldSuperviewSize oldSize: NSSize) {
        super.resize(withOldSuperviewSize: oldSize)
        onCardResize?()
        updateHoverLabel()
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

private final class PillHoverLabel: NSVisualEffectView {
    private lazy var title: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.setAccessibilityElement(false)
        addSubview(label)
        return label
    }()

    func setTitle(_ string: String) -> NSSize {
        title.stringValue = string
        title.sizeToFit()
        let height = bounds.height
        title.setFrameOrigin(NSPoint(x: 8, y: ((height - title.frame.height) / 2).rounded()))
        return NSSize(width: title.frame.width + 16, height: height)
    }

    func animateEntrance() {
        guard let layer else { return }
        let slide = CABasicAnimation(keyPath: "transform.translation.y")
        slide.fromValue = layer.superlayer?.isGeometryFlipped == true ? -8 : 8
        slide.toValue = 0
        slide.isAdditive = true
        slide.duration = HoverPill.openingDuration

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = HoverPill.openingDuration

        let entrance = CAAnimationGroup()
        entrance.animations = [slide, fade]
        entrance.duration = HoverPill.openingDuration
        entrance.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(entrance, forKey: "hoverLabelEntrance")
    }

    // The label overlays the note without taking the editor's clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// One face in the font picker, wearing its own "T".
final class FontChoiceButton: HoverButton {
    var face = NoteFont.sans
}

/// A palette swatch button that carries its hex value.
final class ColorSwatchButton: HoverButton {
    var hex = ""
}
