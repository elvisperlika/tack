import AppKit
import Testing
@testable import swift_executable

@MainActor
struct MarkdownDocumentTests {
    private func font(_ a: NSAttributedString, _ i: Int) -> NSFont? {
        a.attribute(.font, at: i, effectiveRange: nil) as? NSFont
    }

    private func isBold(_ f: NSFont?) -> Bool {
        f.map { NSFontManager.shared.traits(of: $0).contains(.boldFontMask) } ?? false
    }

    @Test func parse() {
        // Inline markers are consumed into an attribute; the asterisks are gone from the string.
        let bold = MarkdownDocument.parse("**milk**")
        #expect(bold.string == "milk", "the ** should be gone: \(bold.string.debugDescription)")
        #expect(
            (bold.attribute(.tackInline, at: 0, effectiveRange: nil) as? String) == "bold"
                && isBold(font(bold, 0)), "content should be marked and rendered bold")

        // '#' is consumed too; the line carries a heading level and heading font.
        let h = MarkdownDocument.parse("# Title")
        #expect(h.string == "Title", "the '# ' should be gone: \(h.string.debugDescription)")
        #expect((h.attribute(.tackHeading, at: 0, effectiveRange: nil) as? Int) == 1, "h1 level")
        #expect(font(h, 0)?.pointSize == 18, "h1 should be 18pt")

        // Heading + bold compose: bold inside a heading stays heading-sized.
        let hb = MarkdownDocument.parse("# **Big**")
        #expect(hb.string == "Big", "both markers gone: \(hb.string.debugDescription)")
        #expect(font(hb, 0)?.pointSize == 18 && isBold(font(hb, 0)), "heading-sized and bold")

        // List syntax becomes a semantic image attachment plus a space, so content starts at 2.
        let bullet = MarkdownDocument.parse("- milk")
        #expect(bullet.string == "\u{FFFC} milk", "bullet should become an attachment")
        #expect(ListGlyph.at(bullet, 0) == .bullet, "bullet attachment should retain its meaning")

        let open = MarkdownDocument.parse("- [ ] task")
        #expect(open.string == "\u{FFFC} task", "open todo should become an attachment")
        #expect(ListGlyph.at(open, 0) == .todoOpen, "open todo attachment should retain its meaning")
        #expect(open.attribute(.strikethroughStyle, at: 2, effectiveRange: nil) == nil, "open todo not struck")

        let done = MarkdownDocument.parse("- [x] done")
        #expect(done.string == "\u{FFFC} done", "done todo should become an attachment")
        #expect(ListGlyph.at(done, 0) == .todoDone, "done todo attachment should retain its meaning")
        #expect(
            done.attribute(.strikethroughStyle, at: 2, effectiveRange: nil) != nil,
            "a done todo strikes its content")
        let attachment = done.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
        #expect(attachment?.image?.size == NSSize(width: 14, height: 14), "marker image should be crisp at 14pt")
    }

    /// A list item is its glyph and a space, but editing can take the space away: what is left
    /// still saves, whole. Found by the editor stress test, where it crashed the app.
    @Test func listItemWithoutItsSpaceStillSaves() {
        let bare = NSMutableAttributedString(attributedString: MarkdownDocument.parse("- a"))
        bare.deleteCharacters(in: NSRange(location: 1, length: 2))
        #expect(MarkdownDocument.serialize(bare) == "- ", "a glyph left on its own is an empty item")

        let replaced = NSMutableAttributedString(attributedString: MarkdownDocument.parse("- ab"))
        replaced.replaceCharacters(in: NSRange(location: 1, length: 1), with: "x")
        #expect(MarkdownDocument.serialize(replaced) == "- xab", "the character typed over the space is kept")
    }

    /// Spaces after a heading's or a list item's marker are the note's own text: they survive a
    /// save rather than collapsing into the one the marker is written with.
    @Test(arguments: ["#  a", "-  milk", "- [ ]  task", "-  [ ] x"])
    func extraSpacesAfterAMarkerSurvive(_ md: String) {
        #expect(MarkdownDocument.serialize(MarkdownDocument.parse(md)) == md)
    }

    /// Emphasis can't open or close on a space — CommonMark's rule — so text that only looks like
    /// it is saved exactly as typed, instead of turning into something else a save later.
    @Test(arguments: ["_  milk_", "** x**", "~~ x~~", "*a *", "a * b * c"])
    func spacedMarkersAreText(_ md: String) {
        #expect(MarkdownDocument.serialize(MarkdownDocument.parse(md)) == md)
    }

    /// Italic keeps the marker the file wrote it with. Rewriting `_x_` as `*x*` could even move
    /// the emphasis: next to a literal "*" the new marker read as part of a different span.
    @Test(arguments: ["_it_", "a *b* _c_", "m*_x_", "_a_*b*"])
    func italicKeepsItsMarker(_ md: String) {
        #expect(MarkdownDocument.serialize(MarkdownDocument.parse(md)) == md)
    }

    /// A line opening on "* " is a list item and never italic as well: its marker can't be read
    /// twice. It saves as Tack writes every item, and stays that way.
    @Test func starListItemIsNeverAlsoItalic() {
        let once = MarkdownDocument.serialize(MarkdownDocument.parse("* \\*"))
        #expect(once == "- \\*")
        #expect(MarkdownDocument.serialize(MarkdownDocument.parse(once)) == once)
    }

    /// Emphasis the editor laid over a space is written with the space outside its markers — the
    /// only way it reads back as emphasis. Code is literal, so its spaces stay inside.
    @Test func emphasisAroundSpacesSavesReadably() {
        func saved(_ text: String, _ style: InlineStyle, _ range: NSRange) -> String {
            let s = NSMutableAttributedString(string: text, attributes: MarkdownStyle.base)
            s.addAttribute(.tackInline, value: style.rawValue, range: range)
            return MarkdownDocument.serialize(s)
        }
        #expect(saved("a milk b", .bold, NSRange(location: 1, length: 5)) == "a **milk** b")
        #expect(saved("a milk b", .italic, NSRange(location: 2, length: 5)) == "a *milk* b")
        #expect(saved("a b", .bold, NSRange(location: 1, length: 1)) == "a b", "emphasis on a bare space is nothing to write")
        #expect(saved("a x b", .code, NSRange(location: 1, length: 3)) == "a` x `b")
    }

    /// The backward-compat guarantee: a note saved as markdown must survive parse -> serialize
    /// unchanged, so .tack.json stays markdown and pre-Notion notes keep working. In every face,
    /// because switching one re-parses the buffer through this round trip: what a note is set in
    /// must never reach the file.
    @Test(arguments: NoteFont.allCases)
    func roundTrip(family: NoteFont) {
        MarkdownStyle.family = family
        defer { MarkdownStyle.family = .sans }
        let corpus = [
            "**bold**", "*italic*", "`code`", "~~strike~~",
            "# Heading", "## Two", "### Three",
            "- item", "- [ ] task", "- [x] done",
            "# **Big**", "- **milk** 2L",
            "plain text",
            "# Title\nsome **bold** here\n- a\n- b",
            "",
        ]
        for md in corpus {
            let round = MarkdownDocument.serialize(MarkdownDocument.parse(md))
            #expect(round == md, "round-trip in \(family) changed \(md.debugDescription) -> \(round.debugDescription)")
        }
    }
}
