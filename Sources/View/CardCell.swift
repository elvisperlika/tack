import AppKit

/// One card in a `CardGrid`, with what it is written under it — the place a note lives, or the
/// release a card announces. Every card is the same square, so the grid lines them up in a
/// matrix; the label underneath takes as many lines as it needs, so none of it ends in an
/// ellipsis.
class CardCell: NSView {
    /// Every card's side: room for a note's first lines to read at a glance.
    static let side: CGFloat = 300
    private static let labelGap: CGFloat = 4

    let card: NoteCard
    /// A click on the card: the grid lifts it.
    var onPress: () -> Void = {}

    init(label text: String, tooltip: String? = nil) {
        card = NoteCard(size: NSSize(width: Self.side, height: Self.side), blending: .withinWindow)
        let label = Self.label(text, tooltip: tooltip, width: Self.side - 4)
        let labelHeight = label.frame.height
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side + Self.labelGap + labelHeight))

        // Only the card in focus scrolls its own text; the others hand the wheel to the grid.
        card.editor.view.scrollsItself = false
        card.onPress = { [weak self] in self?.onPress() }
        wantsLayer = true
        card.view.frame = NSRect(x: 0, y: labelHeight + Self.labelGap, width: Self.side, height: Self.side)
        card.view.autoresizingMask = []
        card.view.setAccessibilityLabel(text)  // VoiceOver names the card the way its label does
        addSubview(card.view)
        label.setFrameOrigin(NSPoint(x: 2, y: 0))
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("not from a nib") }

    /// Wrapped over as many lines as the text needs. `tooltip` is for a label that stands for
    /// something longer — a note's full key.
    private static func label(_ text: String, tooltip: String?, width: CGFloat) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = false
        label.toolTip = tooltip
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byCharWrapping  // a URL has no spaces to break at
        label.attributedStringValue = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11), .paragraphStyle: paragraph,
                .foregroundColor: NSColor.secondaryLabelColor,
            ])
        let bounds = NSRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude)
        let height = label.cell?.cellSize(forBounds: bounds).height ?? 16
        label.frame = NSRect(x: 0, y: 0, width: width, height: ceil(height))
        return label
    }

    // MARK: - Focus

    private static let liftScale: CGFloat = 1.03
    private static let liftDuration = 0.18

    /// The lifted card's shadow, on a layer of its own under the card. Cut out where the card is:
    /// the card is glass, and a shadow cast under it shows straight through and darkens it.
    private lazy var liftShadow: CALayer = {
        let shadow = CALayer()
        shadow.shadowColor = NSColor.black.cgColor
        shadow.shadowOffset = CGSize(width: 0, height: -6)
        shadow.shadowRadius = 14
        shadow.shadowOpacity = 0
        layer?.insertSublayer(shadow, at: 0)  // below the card
        return shadow
    }()

    /// Picked up or put down. Picked up, the card grows a touch about its own centre and casts a
    /// deeper shadow, as if lifted off the page — and it is the one card whose text scrolls.
    func setFocused(_ focused: Bool) {
        card.editor.view.scrollsItself = focused
        guard let layer else { return }
        let card = self.card.view.frame
        // The layer's anchor is its corner, so the scale is wrapped in a move to the card's
        // centre and back. The label rides along; only the card casts the shadow.
        var lift = CATransform3DMakeTranslation(card.midX, card.midY, 0)
        lift = CATransform3DScale(lift, Self.liftScale, Self.liftScale, 1)
        lift = CATransform3DTranslate(lift, -card.midX, -card.midY, 0)
        let outline = CGPath(
            roundedRect: card, cornerWidth: NoteCard.radius, cornerHeight: NoteCard.radius, transform: nil)
        liftShadow.frame = bounds
        liftShadow.shadowPath = outline
        // Everything around the card, and nothing inside it (even-odd: the card is a hole).
        let around = CGMutablePath()
        around.addRect(bounds.insetBy(dx: -40, dy: -40))
        around.addPath(outline)
        let cutout = CAShapeLayer()
        cutout.path = around
        cutout.fillRule = .evenOdd
        liftShadow.mask = cutout
        layer.zPosition = focused ? 1 : 0  // over its neighbours, without reordering the grid

        let to: (transform: CATransform3D, opacity: Float) =
            focused ? (lift, 0.22) : (CATransform3DIdentity, 0)
        for (target, key, value) in [
            (layer, "transform", to.transform as Any), (liftShadow, "shadowOpacity", to.opacity as Any),
        ] {
            let move = CABasicAnimation(keyPath: key)
            move.fromValue = target.presentation()?.value(forKeyPath: key) ?? target.value(forKeyPath: key)
            move.toValue = value
            move.duration = Self.liftDuration
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)
            target.add(move, forKey: key)
        }
        layer.transform = to.transform
        liftShadow.shadowOpacity = to.opacity
    }
}
