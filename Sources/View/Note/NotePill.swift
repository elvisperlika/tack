import AppKit

/// The note's control cluster, parked in the card's top-right corner. One control instead of
/// three things scattered over the card: at rest it's a bare glass dot; the cursor reaching it
/// opens it leftwards to uncover its dots — typeface, colour, pin level, delete — and clicking
/// any but the last opens that dot's picker in place. It *floats* over the text throughout, the way
/// iOS's new bars do — the note's own words blur under it, so nothing is carved out for it.
///
/// It reads `styler` to know what is currently chosen (which dot to wear, which choice to ring)
/// but never writes to it: a pick, and the live preview a hover shows, both leave through
/// `onFont` / `onColor`, so the assembler stays the one place that decides what choosing means.
final class NotePill: NSObject {
    /// The capsule to mount in the note's card.
    let view: HoverPill

    /// A typeface the user is hovering (`commit: false`) or has chosen (`true`).
    var onFont: (NoteFont, Bool) -> Void = { _, _ in }
    /// A colour the user is hovering (`commit: false`) or has chosen (`true`).
    var onColor: (NSColor, Bool) -> Void = { _, _ in }
    var onDelete: () -> Void = {}
    /// Whether deleting needs a second click: true turns the pill into Confirm / Cancel first.
    var deleteNeedsConfirm: () -> Bool = { true }
    /// A pin level the user picked. The owner moves the note and reports back through
    /// `setPinLevels`, so a move that fails leaves the picker ringing the level it had.
    var onPin: (Int) -> Void = { _ in }
    /// Open the Tack window on every note. nil hides the dot: a card already *in* that window
    /// has nowhere to go.
    var onOpenAll: (() -> Void)?
    /// Bring forward the app, tab or folder this note lives on. nil hides the dot: a floating
    /// note is already sitting on it.
    var onReveal: (() -> Void)?
    /// The icon of where the note lives — its app or its folder — which the reveal dot wears in
    /// place of a symbol, so the dot says where it goes.
    var revealIcon: NSImage? {
        didSet { revealDot.image = revealIcon.map(Self.iconDot) ?? Self.symbolDot("arrow.up.forward.app.fill") }
    }
    /// Turn the dashboard back into the note — the one resting dot while the note is the dashboard.
    var onCollapse: () -> Void = {}
    /// Switch the dashboard between every note and the settings page.
    var onSettings: () -> Void = {}
    /// Switch the dashboard between every note and the release notes.
    var onReleases: () -> Void = {}

    /// Which dashboard page is up. A page's dot wears the stack of notes while its page is up —
    /// the way back — and its own symbol everywhere else.
    var page = DashboardPage.notes {
        didSet {
            Self.dress(settingsDot, home: page == .settings, symbol: "gearshape.fill", name: "Settings")
            Self.dress(releasesDot, home: page == .releases, symbol: "sparkles", name: "What's New")
        }
    }

    private static func dress(_ dot: NSButton, home: Bool, symbol: String, name: String) {
        dot.image = symbolDot(home ? "rectangle.stack.fill" : symbol)
        let label = home ? "All notes" : name
        dot.toolTip = label
        dot.setAccessibilityLabel(label)
    }

    /// What the pill sits on, which decides the dots it offers at rest. One value, so it can't
    /// be on the dashboard and a release note at once.
    enum Role {
        /// A note: its face, colour, pin level, where it lives, and delete.
        case note
        /// The note is the dashboard: the pill keeps its place and its glass, but offers what the
        /// dashboard does rather than what a note does.
        case dashboard
        /// A note to read, not to change — a release note: nothing to offer, so it never shows.
        case reader
    }
    var role = Role.note {
        didSet {
            guard role != oldValue else { return }
            reset()
            for (i, dot) in restingDots.enumerated() { dot.frame = Self.dotFrame(index: i) }
        }
    }

    /// One place a note can be pinned: its level, the menu wording, and the symbol its dot wears.
    typealias PinChoice = (level: Int, label: String, symbol: String)

    private let styler: NoteStyler  // read-only: what is currently chosen
    private let fontDot: NSButton  // wears a "T" in the note's face; opens the face picker
    private let colorDot: NSButton  // wears the note's colour; opens the palette picker
    private let pinDot: NSButton  // wears the current level's symbol; opens the level picker
    private let allDot: NSButton  // a stack of notes; opens the Tack window on all of them
    private let backDot: NSButton  // the dashboard's way back to the note
    private let settingsDot: NSButton  // the dashboard's switch between its notes and settings
    private let releasesDot: NSButton  // the dashboard's switch between its notes and what's new
    private let revealDot: NSButton  // a dashboard card's way to the app it lives on
    private let deleteDot: NSButton  // red: deletes the note

    /// Every dot above, whatever the role: the one list they are mounted from and put away by.
    private var allDots: [NSButton] {
        [deleteDot, fontDot, colorDot, pinDot, revealDot, allDot, releasesDot, settingsDot, backDot]
    }

    /// The cursor is on the card. The pill shows only meanwhile, or while a picker it opened
    /// waits for an answer.
    private var hovered = false

    /// Where this note can be pinned, and where it is. Fewer than two is no choice at all, so
    /// the pin dot stays away — a Finder note, or a card in the Tack window.
    private var pinChoices: [PinChoice] = []
    private var pinCurrent = 0

    /// What the pill is showing. `.font` / `.color` / `.pin` are the picker: the pill widens and
    /// the resting dots give way to the choices, which is why this is a mode and not a bool.
    /// `.confirm` is the delete question, asked in the pill itself.
    private enum Mode { case closed, open, font, color, pin, confirm }
    private var mode = Mode.closed
    private var transitions = 0  // counts calls to set(_:), so a stale ending can tell it is stale
    private var choiceDots: [NSButton] = []  // the picker's dots, built per opening
    /// A hovered face or colour is showing on the note without being chosen. It stays up while
    /// the cursor crosses the gaps between dots — snapping back to the chosen one in every gap
    /// flickered — and is put back only when the cursor leaves the pill or the picker closes.
    private var previewing = false

    // MARK: - Geometry

    // Every size below follows from these three: an 18pt dot in a 24pt-tall capsule. The glyph
    // inside each dot scales with it (see symbolDot and NoteFont.dotImage).
    static let dotSize: CGFloat = 18
    private static let dotGap: CGFloat = 5
    private static let pillPad = NSSize(width: 5, height: 3)
    private static let deleteHex = "FF5F57"  // the red of a window's close button

    static let pillInset: CGFloat = 6  // gap between the pill and the card's top-right corner

    /// Closed, the pill is a circle — same height, so the `height / 2` corner radius rounds it
    /// the whole way with no second radius to keep in sync.
    static var pillClosedSize: NSSize { NSSize(width: pillOpenSize.height, height: pillOpenSize.height) }
    static var pillOpenSize: NSSize { pillSize(dots: 5) }  // the most dots the pill shows at rest

    /// How many dots a note `width` wide can hold — `pillSize` inverted, so the two can't drift.
    /// Never below 1: a picker with nothing in it would be a dead end.
    static func pillDots(fitting width: CGFloat) -> Int {
        let room = width - pillInset * 2 - pillPad.width * 2 + dotGap
        return max(1, Int(room / (dotSize + dotGap)))
    }

    static func pillSize(dots: Int) -> NSSize {
        NSSize(
            width: CGFloat(dots) * dotSize + CGFloat(dots - 1) * dotGap + pillPad.width * 2,
            height: dotSize + pillPad.height * 2)
    }

    /// Where the nth dot sits inside the pill. One formula, so `pillSize` and every dot agree.
    private static func dotFrame(index: Int) -> NSRect {
        NSRect(
            x: pillPad.width + CGFloat(index) * (dotSize + dotGap), y: pillPad.height,
            width: dotSize, height: dotSize)
    }

    /// A dot wearing `symbol`; nil for a dot that wears the current choice, drawn when it changes.
    /// Its place is set whenever it is shown, so every dot starts in the first slot.
    private static func dotButton(_ name: String, symbol: String? = nil, action: Selector) -> NSButton {
        let b = HoverButton(frame: dotFrame(index: 0))
        b.isBordered = false
        b.imagePosition = .imageOnly
        b.setAccessibilityLabel(name)
        b.toolTip = name
        b.image = symbol.map { symbolDot($0) }
        b.action = action
        return b
    }

    /// Where a capsule `width` wide sits on a card of `card` size: its top-right corner `pillInset`
    /// in from the card's. Worked out from the card every time, never from where the capsule was,
    /// so no animation cut short by a resize can leave it somewhere else.
    static func capsuleFrame(width: CGFloat, card: NSSize) -> NSRect {
        let height = pillClosedSize.height
        return NSRect(x: card.width - pillInset - width, y: card.height - pillInset - height, width: width, height: height)
    }

    private static func capsule(cardWidth: CGFloat, cardHeight: CGFloat) -> HoverPill {
        let size = pillClosedSize
        let v = HoverPill(frame: capsuleFrame(width: size.width, card: NSSize(width: cardWidth, height: cardHeight)))
        v.material = .popover
        v.blendingMode = .withinWindow  // blur the note's own text under it, not the desktop
        v.state = .active
        v.appearance = NSAppearance(named: .aqua)
        v.wantsLayer = true
        v.layer?.cornerRadius = size.height / 2
        v.layer?.masksToBounds = true  // rounds the blur; within-window blending is layer-drawn
        v.layer?.borderColor = NSColor.black.withAlphaComponent(0.08).cgColor
        v.layer?.borderWidth = 1
        v.autoresizingMask = [.minXMargin, .minYMargin]  // top-right corner, whatever the size
        // One group to VoiceOver, its dots inside — and something the end-to-end tests can find,
        // so a pill up with no dots in it shows.
        v.setAccessibilityElement(true)
        v.setAccessibilityRole(.group)
        v.setAccessibilityLabel("Note controls")
        return v
    }

    // MARK: - Life cycle

    init(cardWidth: CGFloat, cardHeight: CGFloat, styler: NoteStyler) {
        self.styler = styler
        view = Self.capsule(cardWidth: cardWidth, cardHeight: cardHeight)
        fontDot = Self.dotButton("Font", action: #selector(pickFont))
        colorDot = Self.dotButton("Colour", action: #selector(pickColor))
        pinDot = Self.dotButton("Pin level", action: #selector(pickPin))
        allDot = Self.dotButton("All notes", symbol: "rectangle.stack.fill", action: #selector(openAll))
        revealDot = Self.dotButton(
            "Open where it lives", symbol: "arrow.up.forward.app.fill", action: #selector(revealTapped))
        settingsDot = Self.dotButton("Settings", symbol: "gearshape.fill", action: #selector(settingsTapped))
        releasesDot = Self.dotButton("What's New", symbol: "sparkles", action: #selector(releasesTapped))
        backDot = Self.dotButton(
            "Back to the note", symbol: "arrow.down.right.and.arrow.up.left", action: #selector(collapseTapped))
        deleteDot = Self.dotButton("Delete note", action: #selector(deleteTapped))
        deleteDot.image = Self.symbolDot(
            "trash.fill", fill: Swatch.color(fromHex: Self.deleteHex), ink: .white)
        super.init()

        // One click is the whole gesture for each. Hidden until the pill opens — the clip only
        // hides them from view, and a dot outside the closed pill would still take clicks.
        for dot in allDots {
            dot.target = self
            dot.isHidden = true
            view.addSubview(dot)
        }
        // Nothing at rest: the capsule appears only when the cursor comes onto the card.
        view.isHidden = true
        view.alphaValue = 0
        view.onCardResize = { [weak self] in self?.pinToCorner() }
        refreshDots()
    }

    /// The cursor came onto the card or left it. Arriving, the pill appears and opens — only from
    /// rest, so a picker already up stays as it is. Leaving, only the resting dots go: a picker
    /// is a question already asked and stays up until it's answered or a click on the card drops
    /// it, but whatever it was previewing goes back.
    func cardHovered(_ inside: Bool) {
        hovered = inside
        if inside {
            if mode == .closed, !restingDots.isEmpty { set(.open) }
        } else {
            endPreview()
            if mode == .open { set(.closed) }
        }
    }

    /// A picker's way out — a click on the card, or an answer: back to the resting dots while the
    /// cursor is on the card, gone once it has left.
    func dropPicker() { set(hovered ? .open : .closed) }

    /// The window is reused between notes: never arrive already open. Gone at once — a closing
    /// animation only hides the capsule when it ends.
    func reset() {
        set(.closed, animated: false)
        view.alphaValue = 0
        view.isHidden = true
    }

    /// Put the note's own face or colour back over a hover preview. No-op when nothing is
    /// previewed, so a plain open and close never re-renders the text.
    private func endPreview() {
        guard previewing else { return }
        previewing = false
        switch mode {
        case .font: onFont(styler.family, false)
        case .color: onColor(Swatch.color(fromHex: styler.colorHex), false)
        default: break
        }
    }

    /// The levels the shown note can be pinned at, and the one it is at now. Pushed on every
    /// show and after every move, always while the picker is shut, so nothing needs redrawing.
    func setPinLevels(_ choices: [PinChoice], current: Int) {
        pinChoices = choices
        pinCurrent = current
        // Like the font and colour dots, the pin dot wears what is chosen: the current level.
        let chosen = choices.first { $0.level == current }
        pinDot.image = chosen.map { Self.symbolDot($0.symbol) }
        pinDot.toolTip = chosen?.label
        // Placed now, unanimated: the window is reused, and a delete dot left one slot over by
        // the previous note would otherwise slide into place the first time the pill opens.
        for (i, dot) in restingDots.enumerated() { dot.frame = Self.dotFrame(index: i) }
    }

    /// The dots the open pill shows at rest, from left to right.
    private var restingDots: [NSButton] {
        switch role {
        case .dashboard: return [releasesDot, settingsDot, backDot]
        case .reader: return []
        case .note:
            return [deleteDot, fontDot, colorDot] + (pinChoices.count > 1 ? [pinDot] : [])
                + (onReveal != nil ? [revealDot] : []) + (onOpenAll != nil ? [allDot] : [])
        }
    }

    /// An app or folder icon at dot size. Drawn bare: an app icon carries its own shape, and a
    /// circle around it would only shrink it.
    private static func iconDot(_ icon: NSImage) -> NSImage {
        let size = dotSize
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            icon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
    }

    /// A dot wearing an SF Symbol: white with a grey glyph for the pin level and its picker, red
    /// with a white bin for delete. Centred by the visual weight of its glyph.
    static func symbolDot(
        _ name: String, borderWidth: CGFloat = 1,
        fill: NSColor = NSColor.white.withAlphaComponent(0.75),
        ink: NSColor = NSColor.black.withAlphaComponent(0.75)
    ) -> NSImage {
        let size = dotSize
        let config = NSImage.SymbolConfiguration(pointSize: size - 7, weight: .bold)
            .applying(.init(paletteColors: [ink]))
        let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        let glyph = symbol?.opticallyCenteredBitmap()
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: size - 2, height: size - 2))
            fill.setFill()
            circle.fill()
            NSColor.black.withAlphaComponent(0.15).setStroke()
            circle.lineWidth = borderWidth
            circle.stroke()
            if let symbol, let glyph {
                NSGraphicsContext.current?.cgContext.draw(glyph.image, in: NSRect(
                    x: rect.midX - glyph.center.x, y: rect.midY - glyph.center.y,
                    width: symbol.size.width, height: symbol.size.height))
            }
            return true
        }
    }

    /// The two dots that wear the current choice. Full strength on the colour one: it's the
    /// colour's label, not another sheer wash of it. Refreshed whenever the resting dots are
    /// about to be shown, so they always arrive current.
    func refreshDots() {
        fontDot.image = styler.family.dotImage(size: Self.dotSize)
        colorDot.image = Swatch.image(
            hex: styler.colorHex, size: Self.dotSize, radius: Self.dotSize / 2)
    }

    // MARK: - Modes

    /// What the current mode puts in the pill, left to right.
    private func shownDots() -> [NSButton] {
        switch mode {
        case .closed: return []
        case .open: return restingDots
        case .font, .color, .pin, .confirm: return choiceDots
        }
    }

    /// Lay the row of dots out and size the capsule around it — every dot is the same circle,
    /// so `pillSize` is the one place that arithmetic lives.
    ///
    /// The capsule grows leftwards (`maxX` fixed), so opening it pushes its left edge out and
    /// every dot's right edge stays put. That's what keeps the cursor on the dot it just opened.
    /// Laid out by each button's own width: dots are all `dotSize`, the Confirm / Cancel words wider.
    private func layout() {
        let shown = shownDots()
        let (xs, width) = Self.row(shown)
        for (dot, x) in zip(shown, xs) {
            dot.animator().frame = NSRect(
                x: x, y: Self.pillPad.height, width: dot.frame.width, height: Self.dotSize)
        }
        guard let card = view.superview?.bounds.size else { return }
        view.animator().frame = Self.capsuleFrame(width: width, card: card)
    }

    /// The card was resized: straight back into its corner, at the size the mode wants.
    private func pinToCorner() {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            layout()
        }
    }

    /// Each dot's x inside the pill, and the pill's width around them.
    private static func row(_ dots: [NSButton]) -> (xs: [CGFloat], width: CGFloat) {
        var x = pillPad.width
        var xs: [CGFloat] = []
        for dot in dots {
            xs.append(x)
            x += dot.frame.width + dotGap
        }
        return (xs, dots.isEmpty ? pillClosedSize.width : x - dotGap + pillPad.width)
    }

    /// Move the pill to `mode`, growing it leftwards from its right edge so the corner it's
    /// parked in stays put. Whatever the mode shows is just an ordered list of dots, so one
    /// width and one layout serve the three dots and both pickers alike.
    private func set(_ mode: Mode, animated: Bool = true) {
        guard mode != self.mode else { return }
        endPreview()  // read against the mode being left, before it changes
        self.mode = mode
        transitions += 1
        let transition = transitions
        let spent = choiceDots  // the picker dots the previous mode built; dropped once faded out
        switch mode {
        case .closed, .open: choiceDots = []
        case .font: choiceDots = fontChoices()
        case .color: choiceDots = colorChoices()
        case .pin: choiceDots = pinDots()
        case .confirm: choiceDots = confirmButtons()
        }
        choiceDots.forEach(view.addSubview)
        if mode == .open { refreshDots() }  // before they're shown, so they arrive current

        let shown = shownDots()
        let gone = spent + allDots.filter { !shown.contains($0) }
        // Dots that weren't on screen yet: the ones that fade in as the capsule opens.
        let arriving = shown.filter { $0.isHidden || choiceDots.contains($0) }
        // They start already where they'll end up on screen — offset by however far the left
        // edge is about to travel — so they hold still while the capsule grows. Left at their old
        // spot they slid under the cursor one after another, and each kept its hover zoom.
        let (xs, width) = Self.row(shown)
        let growth = width - view.frame.width
        for (dot, x) in zip(shown, xs) where arriving.contains(dot) {
            dot.setFrameOrigin(NSPoint(x: x - growth, y: Self.pillPad.height))
        }
        shown.forEach { $0.isHidden = false }
        // Hide the outgoing dots now, not on completion: a delete dot lingering under the swatches
        // for the length of the animation is a note deleted by accident. Closing is the exception —
        // there the shrinking capsule is *meant* to wipe them away.
        if mode != .closed { gone.forEach { $0.isHidden = true } }
        if mode != .closed { view.isHidden = false }  // the dot appears, then grows open

        NSAnimationContext.runAnimationGroup(
            { ctx in
                ctx.duration = animated ? Self.openDuration : 0
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                layout()
                view.animator().alphaValue = mode == .closed ? 0 : 1
            },
            completionHandler: {
                spent.forEach { $0.removeFromSuperview() }
                // Only the latest transition's ending counts: a close that a hover has already
                // overtaken must not hide the dots the reopening has just shown.
                guard transition == self.transitions, mode == .closed else { return }
                gone.forEach { $0.isHidden = true }
                self.view.isHidden = true
            })
        if animated && mode != .closed { popIn(arriving) }
    }

    private static let openDuration: CFTimeInterval = 0.3

    /// Once the capsule has finished growing, the arriving dots pop out of it all together:
    /// each fades in while springing up from a smaller size about its own centre.
    private func popIn(_ dots: [NSButton]) {
        let start = CACurrentMediaTime() + Self.openDuration
        for dot in dots {
            guard let layer = dot.layer else { continue }  // HoverButtons are layer-backed once mounted
            let c = CGPoint(x: dot.bounds.midX, y: dot.bounds.midY)
            // Scaled about the centre: a view layer's anchor sits at its bottom-left corner.
            var small = CATransform3DMakeTranslation(c.x, c.y, 0)
            small = CATransform3DScale(small, 0.4, 0.4, 1)
            small = CATransform3DTranslate(small, -c.x, -c.y, 0)

            let grow = CASpringAnimation(keyPath: "transform")
            grow.fromValue = small
            grow.toValue = CATransform3DIdentity
            grow.damping = 16
            grow.stiffness = 220
            grow.duration = grow.settlingDuration
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.18
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for (key, anim) in [("arriveGrow", grow as CABasicAnimation), ("arriveFade", fade)] {
                anim.beginTime = start
                anim.fillMode = .backwards  // hidden and small until the capsule is open
                layer.add(anim, forKey: key)
            }
        }
    }

    // MARK: - Pickers

    /// One dot per typeface, each wearing its own "T". Hovering previews the face in the note's
    /// own text, which is the thing you actually want to read it in.
    private func fontChoices() -> [NSButton] {
        NoteFont.allCases.enumerated().map { i, face in
            let b = FontChoiceButton(frame: Self.dotFrame(index: i))
            b.isBordered = false
            b.imagePosition = .imageOnly
            b.setAccessibilityLabel(face.rawValue)
            b.toolTip = face.rawValue
            b.face = face
            b.image = face.dotImage(
                size: Self.dotSize, borderWidth: face == styler.family ? 2 : 1)
            b.target = self
            b.action = #selector(fontChosen(_:))
            b.onHover = { [weak self] inside in
                guard let self, inside else { return }  // leaving a dot keeps its preview
                previewing = true
                onFont(face, false)
            }
            return b
        }
    }

    /// One dot per palette colour. shortcut: colours past what the note is wide enough to hold
    /// are dropped, and nothing else lists them; wrap the strip onto a second row if palettes
    /// that long turn up.
    private func colorChoices() -> [NSButton] {
        // The superview is the note's card; it is only nil before the pill is mounted.
        let card = view.superview?.bounds.width ?? NotePreferences.shared.defaultSize.width
        return NotePreferences.shared.palette.prefix(Self.pillDots(fitting: card)).enumerated().map {
            i, hex in
            let b = ColorSwatchButton(frame: Self.dotFrame(index: i))
            b.isBordered = false
            b.imagePosition = .imageOnly
            let name = NotePreferences.name(ofColor: hex)
            b.setAccessibilityLabel(name)
            b.toolTip = name
            b.hex = hex
            b.image = Swatch.image(
                hex: hex, size: Self.dotSize, radius: Self.dotSize / 2,
                borderWidth: hex == styler.colorHex ? 2 : 1)
            b.onHover = { [weak self] inside in
                guard let self, inside else { return }  // leaving a dot keeps its preview
                previewing = true
                onColor(Swatch.color(fromHex: hex), false)
            }
            b.target = self
            b.action = #selector(colorChosen(_:))
            return b
        }
    }

    /// One dot per level the note can be pinned at; the current one wears the heavier ring,
    /// like the chosen face and colour do. No hover preview: a level has nothing to show early.
    private func pinDots() -> [NSButton] {
        pinChoices.enumerated().map { i, choice in
            let b = Self.dotButton(choice.label, action: #selector(pinChosen(_:)))
            b.image = Self.symbolDot(choice.symbol, borderWidth: choice.level == pinCurrent ? 2 : 1)
            b.tag = choice.level
            b.target = self
            return b
        }
    }

    /// Keep Cancel on the side where the trash was.
    private func confirmButtons() -> [NSButton] {
        [
            Self.wordButton("Cancel", fill: NSColor.white.withAlphaComponent(0.75),
                            ink: NSColor.black.withAlphaComponent(0.65),
                            target: self, action: #selector(cancelDelete)),
            Self.wordButton("Confirm", fill: Swatch.color(fromHex: Self.deleteHex), ink: .white,
                            target: self, action: #selector(confirmDelete)),
        ]
    }

    /// A capsule the height of a dot, holding a word instead of a glyph.
    private static func wordButton(
        _ title: String, fill: NSColor, ink: NSColor, target: AnyObject, action: Selector
    ) -> NSButton {
        let label = NSAttributedString(
            string: title,
            attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: ink])
        let labelSize = label.size()
        let size = NSSize(width: ceil(labelSize.width) + 16, height: dotSize)
        let b = HoverButton(frame: NSRect(origin: dotFrame(index: 0).origin, size: size))
        b.hoverScale = 1.05  // a word is several dots wide: the dots' swell would balloon it
        b.isBordered = false
        b.ignoresMultiClick = true  // a second click on the old trash position can land here
        b.imagePosition = .imageOnly
        b.image = NSImage(size: size, flipped: false) { rect in
            let outline = rect.insetBy(dx: 1, dy: 1)
            let radius = outline.height / 2
            let shape = NSBezierPath(roundedRect: outline, xRadius: radius, yRadius: radius)
            fill.setFill()
            shape.fill()
            NSColor.black.withAlphaComponent(0.15).setStroke()
            shape.stroke()
            label.draw(at: NSPoint(x: rect.midX - labelSize.width / 2, y: rect.midY - labelSize.height / 2))
            return true
        }
        b.setAccessibilityLabel(title == "Confirm" ? "Confirm delete" : "Cancel delete")
        b.target = target
        b.action = action
        return b
    }

    // MARK: - Actions

    @objc private func pickFont() { set(.font) }
    @objc private func pickColor() { set(.color) }
    @objc private func pickPin() { set(.pin) }

    @objc private func pinChosen(_ sender: NSButton) {
        onPin(sender.tag)
        dropPicker()
    }
    @objc private func deleteTapped() {
        if deleteNeedsConfirm() { set(.confirm) } else { onDelete() }
    }
    @objc private func confirmDelete() {
        set(.closed, animated: false)  // the window is reused: the next note must not open on the question
        onDelete()
    }
    @objc private func cancelDelete() { dropPicker() }
    @objc private func openAll() { onOpenAll?() }
    @objc private func collapseTapped() { onCollapse() }
    @objc private func settingsTapped() { onSettings() }
    @objc private func releasesTapped() { onReleases() }
    @objc private func revealTapped() { onReveal?() }

    @objc private func fontChosen(_ sender: NSButton) {
        guard let choice = sender as? FontChoiceButton else { return }
        previewing = false  // a commit is not a preview to put back
        onFont(choice.face, true)
        dropPicker()
    }

    @objc private func colorChosen(_ sender: NSButton) {
        guard let swatch = sender as? ColorSwatchButton else { return }
        previewing = false  // a commit is not a preview to put back
        onColor(Swatch.color(fromHex: swatch.hex), true)
        dropPicker()
    }
}
