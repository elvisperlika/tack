import AppKit
import Testing
@testable import swift_executable

@MainActor
struct DragGlassViewTests {
    /// The text view and scroll views inside a card keep tracking areas of their own, whose exits
    /// reach the card up the responder chain. Read as the card's own, one shut the pill while the
    /// cursor was still on the note — typing did it — until the cursor left and came back.
    @Test func anotherAreasExitIsNotTheCardsOwn() throws {
        let glass = DragGlassView(frame: NSRect(x: 0, y: 0, width: 300, height: 300))
        var reported: [Bool] = []
        glass.onHover = { reported.append($0) }
        glass.updateTrackingAreas()  // its own area, as a window would give it
        let exit = try #require(NSEvent.enterExitEvent(
            with: .mouseExited, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        glass.mouseExited(with: exit)
        #expect(reported.isEmpty, "an exit from some other area is not the cursor leaving the card")
    }
}
