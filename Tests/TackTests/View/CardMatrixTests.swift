import AppKit
import Testing
@testable import swift_executable

@MainActor
struct CardMatrixTests {
    private let side = CardCell.side, gap = CardMatrix.gap

    /// As many columns as the width holds, the block centred, and a row as tall as its tallest
    /// label: the cards line up in a matrix whatever their labels say.
    @Test func cardsFillRowsAndCentre() {
        let width = 3 * side + 2 * gap + 68  // room for three cards and their gaps, with 68pt to spare
        let (origins, height) = CardMatrix.layout(heights: [250, 260, 250, 250], width: width)
        let left: CGFloat = 34
        #expect(origins.map(\.x) == [left, left + side + gap, left + 2 * (side + gap), left], "three to a row, centred")
        #expect(origins.map(\.y) == [gap, gap, gap, gap + 260 + gap], "the second row starts under the tallest of the first")
        #expect(height == gap + 260 + gap + 250 + gap)
    }

    /// Narrowed, the grid takes fewer columns, down to one, which hugs the left edge rather than
    /// running off it.
    @Test func narrowerPagesTakeFewerColumns() {
        let two = CardMatrix.layout(heights: [250, 250, 250], width: 2 * side + 3 * gap)
        #expect(two.origins.map(\.y) == [gap, gap, gap + 250 + gap], "two to a row")
        let one = CardMatrix.layout(heights: [250, 250], width: 100)
        #expect(one.origins == [CGPoint(x: gap, y: gap), CGPoint(x: gap, y: gap + 250 + gap)], "one to a row, at the edge")
    }

    /// A card glides only when its place in the grid changes. Sliding along with the centred block
    /// follows the window's edge at once: a glide restarted on every pass of a resize left the
    /// cards trailing behind it.
    @Test func onlyAChangeOfPlaceGlides() {
        _ = NSApplication.shared
        let matrix = CardMatrix(frame: NSRect(x: 0, y: 0, width: 2 * side + 3 * gap, height: 1200))
        let window = NSWindow(contentRect: matrix.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = matrix
        let cards = (0..<3).map { _ in CardCell(label: "x") }
        cards.forEach(matrix.addSubview)
        func resize(to width: CGFloat) {
            matrix.setFrameSize(NSSize(width: width, height: 1200))
            matrix.needsLayout = true
            matrix.layoutSubtreeIfNeeded()
        }
        func gliding() -> Int {
            cards.filter { ($0.layer?.animationKeys() ?? []).contains { $0.hasPrefix("glide") } }.count
        }
        resize(to: 2 * side + 3 * gap)
        #expect(gliding() == 0, "arriving cards are put down, not flown in")
        resize(to: 2 * side + 3 * gap + 40)
        #expect(gliding() == 0, "wider but still two columns: the block slides, no card changes place")
        resize(to: 3 * side + 4 * gap)
        #expect(gliding() == 3, "three columns: the third card moves up, and the block re-centres under them all")
    }

    @Test func emptyPageIsJustItsMargin() {
        let (origins, height) = CardMatrix.layout(heights: [], width: 760)
        #expect(origins.isEmpty && height == gap)
    }
}
