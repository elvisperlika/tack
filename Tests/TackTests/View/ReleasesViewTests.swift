import CoreGraphics
import Testing
@testable import swift_executable

@MainActor
struct ReleasesViewTests {
    @Test func cardCentring() {
        // A 400pt viewport, and the page can scroll from 0 to 432.
        func centre(_ card: ClosedRange<CGFloat>) -> CGFloat {
            ReleasesView.centredOffset(card: card, viewport: 400, limits: 0...432)
        }
        #expect(centre(316...516) == 216, "a card is centred in the page")
        #expect(centre(100...300) == 0, "the first card is centred by the room above it")
        #expect(centre(532...732) == 432, "the last card is centred by the room below it")
        #expect(centre(10...110) == 0, "never above the top of the page")
        #expect(centre(316...1016) == 316, "a card taller than the page lines up its top, so its title shows")
    }
}
