import Foundation
import Testing
@testable import swift_executable

@MainActor
struct BlocksTests {
    /// Block mode's walk: Esc selects the caret's block, ↑/↓ step, Enter re-enters at its end.
    @Test func navigation() throws {
        let text = "# Title\nbody\n\nlast" as NSString
        let first = Blocks.range(in: text, at: 3)
        #expect(text.substring(with: first) == "# Title\n", "the caret's block is its paragraph")
        #expect(Blocks.step(from: first, by: -1, in: text) == nil, "nothing above the first block")

        let second = try #require(Blocks.step(from: first, by: 1, in: text))
        #expect(text.substring(with: second) == "body\n", "↓ should step to the next block")
        #expect(Blocks.step(from: second, by: -1, in: text) == first, "↑ should step back")

        let blank = try #require(Blocks.step(from: second, by: 1, in: text))
        #expect(text.substring(with: blank) == "\n", "an empty block is a block")
        let last = try #require(Blocks.step(from: blank, by: 1, in: text))
        #expect(Blocks.step(from: last, by: 1, in: text) == nil, "nothing below the last block")

        // Enter drops in after the text, never after the newline (that is the next block).
        #expect(Blocks.contentEnd(first, in: text) == 7, "caret lands at the end of the block's text")
        #expect(Blocks.contentEnd(last, in: text) == text.length, "a block without a newline ends at its end")
    }
}
