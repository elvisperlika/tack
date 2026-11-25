import AppKit

/// A page of square cards in as many columns as it is wide — the dashboard's notes and its
/// release notes alike. It owns the layout and which card is lifted; what a card shows, and
/// what happens to it, belongs to whoever adds it. Generic over the cell, so its owner gets its
/// own cells back, typed, without keeping a second list in step.
final class CardGrid<Cell: CardCell> {
    /// The scrolling page, to mount in the dashboard — over the whole card, strip included.
    let view: FocusScrollView
    private(set) var cells: [Cell] = []
    private let matrix = CardMatrix()
    private let placeholder: NSTextField
    /// The card last clicked: the one that scrolls its own text, and sits lifted off the rest.
    private weak var focused: Cell?

    init(placeholder text: String) {
        view = FocusScrollView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        view.topBand = 30  // cards scroll up under the strip the dashboard is dragged by
        view.bottomFade = 16
        view.autoresizingMask = [.width, .height]
        view.drawsBackground = false
        // No scroller to see: the wheel and the trackpad still scroll, like a note's own text.
        view.hasVerticalScroller = false
        matrix.frame = NSRect(origin: .zero, size: view.contentSize)
        matrix.autoresizingMask = [.width]  // the clip view owns the width; layout() sets the height
        view.documentView = matrix
        placeholder = NSTextField(labelWithString: text)
        placeholder.textColor = .secondaryLabelColor
        placeholder.sizeToFit()
        matrix.addSubview(placeholder)
        matrix.onPress = { [weak self] in self?.unfocus() }
    }

    func add(_ cell: Cell) {
        cell.onPress = { [weak self, weak cell] in self?.focus(cell) }
        cells.append(cell)
        matrix.addSubview(cell)
        changed()
    }

    func remove(_ cell: Cell) {
        cells.removeAll { $0 === cell }
        cell.removeFromSuperview()
        changed()
    }

    func removeAll() {
        cells.forEach { $0.removeFromSuperview() }
        cells = []
        changed()
    }

    /// Put down whichever card is lifted, and end its editing — a click anywhere off the cards.
    func unfocus() {
        focus(nil)
        matrix.window?.makeFirstResponder(nil)
    }

    /// Lift `cell` and let it scroll its own text; whichever was lifted before settles back.
    private func focus(_ cell: Cell?) {
        guard cell !== focused else { return }
        focused?.setFocused(false)
        cell?.setFocused(true)
        focused = cell
    }

    private func changed() {
        placeholder.isHidden = !cells.isEmpty
        matrix.needsLayout = true
    }
}

/// Lays square cards out in rows, as many to a row as the width holds, the block centred; a row
/// is as tall as its tallest label. A card that changes place in the grid glides there.
///
/// ponytail: every cell is built up front. Fine for the counts a person accumulates; if that ever
/// stops being true, draw unfocused cells as a plain tinted view and swap in a real card on click.
final class CardMatrix: NSView {
    static let gap: CGFloat = 16

    override var isFlipped: Bool { true }  // rows fill top-down, the way they're read

    /// A click between the cards.
    var onPress: () -> Void = {}

    override func mouseDown(with event: NSEvent) { onPress() }

    /// How many cards fit across a page `width` wide — never fewer than one.
    static func columns(fitting width: CGFloat) -> Int {
        max(1, Int((width - gap) / (CardCell.side + gap)))
    }

    /// Where each of `heights.count` cards goes on a page `width` wide, top-down, and how tall
    /// the page is: as many columns as fit, the block centred.
    static func layout(heights: [CGFloat], width: CGFloat) -> (origins: [NSPoint], height: CGFloat) {
        let side = CardCell.side
        let columns = columns(fitting: width)
        let used = CGFloat(columns) * side + CGFloat(columns - 1) * gap
        let left = max(gap, ((width - used) / 2).rounded())
        var origins: [NSPoint] = []
        var y = gap
        for start in stride(from: 0, to: heights.count, by: columns) {
            let row = heights[start..<min(start + columns, heights.count)]
            for i in row.indices { origins.append(NSPoint(x: left + CGFloat(i - start) * (side + gap), y: y)) }
            y += (row.max() ?? 0) + gap
        }
        return (origins, y)
    }

    /// The cards that already have a place. A card arriving (a reload, a new note) is put down
    /// where it belongs; only one that already sat somewhere slides to its new spot — otherwise
    /// every card of a fresh grid would fly in from the corner.
    private let placed = NSHashTable<NSView>.weakObjects()
    /// The last layout's column count, and each card's place in the order: what tells a card that
    /// changed place apart from one that only slid along with the centred block.
    private var lastColumns = 0
    private var lastIndex: [ObjectIdentifier: Int] = [:]

    override func layout() {
        super.layout()
        let cards = subviews.compactMap { $0 as? CardCell }
        for other in subviews where !(other is CardCell) {  // the placeholder, alone on an empty page
            other.setFrameOrigin(NSPoint(x: Self.gap, y: Self.gap))
        }
        let (origins, needed) = Self.layout(heights: cards.map(\.frame.height), width: bounds.width)
        let columns = Self.columns(fitting: bounds.width)
        for (i, (card, origin)) in zip(cards, origins).enumerated() {
            place(card, at: origin, glide: columns != lastColumns || lastIndex[ObjectIdentifier(card)] != i)
        }
        lastColumns = columns
        lastIndex = Dictionary(uniqueKeysWithValues: cards.enumerated().map { (ObjectIdentifier($1), $0) })
        // At least as tall as what the scroll view shows: the empty space under the last row is
        // still the grid, and a click there has to reach it (to drop the focus) rather than
        // fall through to the card behind.
        let shown = enclosingScrollView.map { $0.contentSize.height - $0.contentInsets.top - $0.contentInsets.bottom } ?? 0
        let height = max(needed, shown)
        // Guarded: setFrameSize re-enters layout, and an unconditional set would never settle.
        if abs(frame.height - height) > 0.5 {
            setFrameSize(NSSize(width: frame.width, height: height))
        }
    }

    private static let glideDuration: CFTimeInterval = 0.35
    private var glides = 0  // names each glide, so a new one adds to those under way

    /// The card goes to `origin` at once; a card that changed place in the grid (`glide`) is then
    /// shown travelling there, easing in and out. Only the travel is animated, and additively:
    /// the card is already where it belongs, so the block it sits in keeps following the window's
    /// edge meanwhile, and a glide that starts before the last one ends picks up from where the
    /// card is rather than restarting — a fresh animation on every pass of a resize left the
    /// cards trailing the edge.
    private func place(_ card: NSView, at origin: NSPoint, glide: Bool) {
        let arriving = !placed.contains(card)
        placed.add(card)
        guard card.frame.origin != origin else { return }
        let before = card.layer?.position
        card.setFrameOrigin(origin)
        guard glide, !arriving, let layer = card.layer, let before else { return }
        let travel = CABasicAnimation(keyPath: "position")
        travel.isAdditive = true
        travel.fromValue = NSValue(point: NSPoint(x: before.x - layer.position.x, y: before.y - layer.position.y))
        travel.toValue = NSValue(point: .zero)
        travel.duration = Self.glideDuration
        travel.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        glides += 1
        layer.add(travel, forKey: "glide-\(glides)")
    }
}
