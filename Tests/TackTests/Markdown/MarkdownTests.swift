import Foundation
import Testing
@testable import swift_executable

@MainActor
struct MarkdownTests {
    private func styles(_ s: String) -> [Markdown.Style] { Markdown.spans(in: s).map(\.style) }

    @Test func spans() {
        // Content excludes the markers, and both marker runs are reported so they can be dimmed.
        let b = Markdown.spans(in: "a **milk** b")
        #expect(b.count == 1 && b[0].style == .inline(.bold), "one bold span expected: \(b)")
        #expect(b[0].content == NSRange(location: 4, length: 4), "content should be 'milk': \(b[0])")
        #expect(
            b[0].markers == [NSRange(location: 2, length: 2), NSRange(location: 8, length: 2)],
            "markers should be the two '**': \(b[0])")

        // The lookaround guard: the inner '*' of '**' must not read as italic.
        #expect(styles("**bold**") == [.inline(.bold)], "italic fired inside bold: \(styles("**bold**"))")
        #expect(styles("*it*") == [.inline(.italic)], "italic")
        #expect(styles("_it_") == [.inline(.italic)], "underscore italic")
        #expect(styles("snake_case_here").isEmpty, "underscores inside a word are not italic")

        // First claim wins, and code claims first.
        #expect(styles("`**x**`") == [.inline(.code)], "code should claim its span: \(styles("`**x**`"))")

        let h = Markdown.spans(in: "## Shopping")
        #expect(h.count == 1 && h[0].style == .heading(2), "should be an h2: \(h)")
        #expect(h[0].content == NSRange(location: 3, length: 8), "content should be 'Shopping': \(h[0])")
        #expect(styles("# a") == [.heading(1)] && styles("### a") == [.heading(3)], "levels 1 and 3")
        #expect(styles("#### a").isEmpty, "four hashes is not a heading we style")

        // A todo line must never also read as a bullet.
        #expect(styles("- [ ] pay rent") == [.todo(done: false)], "unticked: \(styles("- [ ] pay rent"))")
        #expect(styles("- [x] pay rent") == [.todo(done: true)], "ticked")
        #expect(styles("- [X] pay rent") == [.todo(done: true)], "uppercase X ticks too")
        #expect(styles("- milk") == [.bullet], "plain bullet")

        #expect(styles("~~gone~~") == [.inline(.strike)], "strike")
        #expect(styles("just text").isEmpty, "plain text has no spans — the no-migration case")
        #expect(styles("**foo").isEmpty, "unterminated bold is not a span")

        // Line rules are reported before inline ones, so styling composes rather than flattens.
        #expect(styles("- **milk** 2L") == [.bullet, .inline(.bold)], "bullet then bold: \(styles("- **milk** 2L"))")
        #expect(styles("# Shopping\n- milk") == [.heading(1), .bullet], "line rules match per line")
    }

    /// The autoformat trigger: a pattern is consumed only when its closing marker is under the
    /// caret, so typing the final delimiter is what fires it.
    @Test func inlineClosing() {
        let b = Markdown.inlineClosingAt(8, in: "**bold**")
        #expect(b?.style == .bold && b?.range == NSRange(location: 0, length: 8), "bold closes at 8")
        #expect(Markdown.inlineClosingAt(5, in: "**bold**") == nil, "no completion mid-span")

        let c = Markdown.inlineClosingAt(3, in: "`x`")
        #expect(c?.style == .code && c?.range == NSRange(location: 0, length: 3), "code closes at 3")

        #expect(Markdown.inlineClosingAt(3, in: "*i* z")?.style == .italic, "italic closes at its '*'")
        #expect(Markdown.inlineClosingAt(5, in: "*i* z") == nil, "caret past the span doesn't fire")
    }
}
