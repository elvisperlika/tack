import AppKit

/// Drags the note itself instead of isMovableByWindowBackground: the clamp applies *before*
/// each move, so the note stops dead at the tracked window's border — AppKit's own drag moved
/// it out first and let the delegate snap it back, which flickered at the edge.
final class DragGlassView: NSVisualEffectView {
    var onDrag: ((NSPoint) -> Void)?  // proposed window origin, Cocoa coords
    var onPress: (() -> Void)?  // a click anywhere on the card: dismisses an open picker
    var onHover: ((Bool) -> Void)?  // the cursor came onto the card or left it: the pill shows meanwhile
    private var hoverArea: NSTrackingArea?

    /// The cursor is on the card now, in this window rather than one over it. For a card that
    /// appears or reloads under a cursor that hasn't moved, which sends no entry.
    var containsCursor: Bool {
        guard let window else { return false }
        let cursor = NSEvent.mouseLocation
        let point = convert(window.convertPoint(fromScreen: cursor), from: nil)
        return visibleRect.contains(point)
            && NSWindow.windowNumber(at: cursor, belowWindowWithWindowNumber: 0) == window.windowNumber
    }

    // `.activeAlways` because Tack is an agent: the note is almost never in the active app.
    // `.inVisibleRect` follows the card as it resizes and as a scroll view uncovers it.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard hoverArea == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    // Only this card's own area counts. The text view and the scroll views inside it keep areas
    // of their own, whose entries and exits travel up the responder chain to here; read as the
    // card's, they shut the pill with the cursor still on it, and it stayed shut until the cursor
    // left and came back. Those go on up the chain, as they did before the card listened.
    override func mouseEntered(with event: NSEvent) {
        guard let hoverArea, event.trackingArea === hoverArea else { return super.mouseEntered(with: event) }
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        guard let hoverArea, event.trackingArea === hoverArea else { return super.mouseExited(with: event) }
        guard !containsCursor else { return }  // an exit with the cursor still on the card isn't one
        onHover?(false)
    }
    // nil unless a drag actually began on the glass. A mouseDragged with no grab is one that
    // bubbled up the responder chain — e.g. a checkbox click in the text view, whose mouseDown we
    // handled without consuming the gesture. Acting on it would drag the note with a stale offset,
    // so it's ignored: the glass only moves the note for drags it started itself.
    private var grab: NSPoint?

    override func mouseDown(with event: NSEvent) {
        onPress?()
        guard let origin = window?.frame.origin else { return }
        let mouse = NSEvent.mouseLocation
        grab = NSPoint(x: mouse.x - origin.x, y: mouse.y - origin.y)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let grab else { return }
        let mouse = NSEvent.mouseLocation
        onDrag?(NSPoint(x: mouse.x - grab.x, y: mouse.y - grab.y))
    }

    override func mouseUp(with event: NSEvent) { grab = nil }
}
