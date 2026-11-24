import AppKit
import Testing
@testable import swift_executable

@MainActor
struct MarkdownInputTests {
    @Test func listEditing() throws {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        tv.string = "- "
        tv.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(MarkdownInput.listRule(tv), "typing '- ' should create a bullet")
        let ts = try #require(tv.textStorage, "text view needs storage")
        #expect(ListGlyph.at(ts, 0) == .bullet, "live bullet should be an attachment")

        ts.append(NSAttributedString(string: "milk", attributes: MarkdownStyle.base))
        tv.setSelectedRange(NSRange(location: ts.length, length: 0))
        #expect(
            MarkdownInput.handle(#selector(NSStandardKeyBindingResponding.insertNewline(_:)), tv),
            "Enter should continue a bullet list")
        #expect(ListGlyph.at(ts, 7) == .bullet, "continued list should use a bullet attachment")
        #expect(MarkdownDocument.serialize(ts) == "- milk\n- ", "live bullet list should serialize")
    }

    /// Enter on an item whose space was typed over continues the list rather than reading the
    /// item as empty and deleting its text; Enter on a glyph left alone at the very end removes it.
    @Test func enterOnAnItemWithoutItsSpace() throws {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        let ts = try #require(tv.textStorage)
        ts.setAttributedString(MarkdownDocument.parse("- ab"))
        ts.replaceCharacters(in: NSRange(location: 1, length: 1), with: "x")
        tv.setSelectedRange(NSRange(location: ts.length, length: 0))
        #expect(MarkdownInput.handle(#selector(NSStandardKeyBindingResponding.insertNewline(_:)), tv))
        #expect(MarkdownDocument.serialize(ts) == "- xab\n- ", "the item keeps its text and the list goes on")

        ts.setAttributedString(MarkdownDocument.parse("- a"))
        ts.deleteCharacters(in: NSRange(location: 1, length: 2))
        tv.setSelectedRange(NSRange(location: ts.length, length: 0))
        #expect(MarkdownInput.handle(#selector(NSStandardKeyBindingResponding.insertNewline(_:)), tv))
        #expect(ts.string.isEmpty, "Enter on an empty item drops its marker: \(ts.string.debugDescription)")
    }

    /// ⌘B over a list used to replace every attribute in the selection, list markers included.
    @Test func inlineToggleKeepsListMarkers() {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        let source = "# t\n- a\n- [x] b"
        tv.textStorage?.setAttributedString(MarkdownDocument.parse(source))
        tv.setSelectedRange(NSRange(location: 0, length: (tv.string as NSString).length))
        MarkdownInput.toggle(.bold, tv)
        let bold = tv.textStorage.map(MarkdownDocument.serialize)
        #expect(bold == "# **t**\n- **a**\n- [x] **b**", "bold must keep headings and markers: \(bold ?? "")")
        MarkdownInput.toggle(.bold, tv)
        let plain = tv.textStorage.map(MarkdownDocument.serialize)
        #expect(plain == source, "toggling back must restore the note: \(plain ?? "")")

        // Un-heading a line keeps the bold inside it.
        tv.textStorage?.setAttributedString(MarkdownDocument.parse("# a **b**"))
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        _ = MarkdownInput.handle(#selector(NSStandardKeyBindingResponding.deleteBackward(_:)), tv)
        let body = tv.textStorage.map(MarkdownDocument.serialize)
        #expect(body == "a **b**", "backspace at a heading's start must keep inline styles: \(body ?? "")")
    }

    /// Italic the user restyles is written in Tack's own form, whatever marker it was read with.
    @Test func restyledItalicForgetsItsMarker() {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        tv.textStorage?.setAttributedString(MarkdownDocument.parse("_it_"))
        tv.setSelectedRange(NSRange(location: 0, length: 2))
        MarkdownInput.toggle(.bold, tv)
        MarkdownInput.toggle(.italic, tv)
        #expect(tv.textStorage.map(MarkdownDocument.serialize) == "*it*")
    }

    /// Blocks own their style: anywhere inside a heading block reports that heading, including its
    /// very start, where the caret's neighbour is the previous block's newline.
    @Test func blockStyleAtCaret() {
        let doc = MarkdownDocument.parse("# Title\nbody\n## Two")
        let start = (doc.string as NSString).range(of: "Title").location
        #expect(MarkdownInput.blockHeading(doc, at: start) == 1, "block start should still be H1")
        #expect(MarkdownInput.blockHeading(doc, at: start + 3) == 1, "mid-block should be H1")
        let body = (doc.string as NSString).range(of: "body").location
        #expect(MarkdownInput.blockHeading(doc, at: body) == nil, "a body block has no heading")
        #expect(
            MarkdownInput.blockHeading(doc, at: (doc.string as NSString).range(of: "Two").location) == 2,
            "the last block should be H2")
        // An empty block carries no mark, so there is nothing to report.
        let blank = MarkdownDocument.parse("a\n\nb")
        #expect(MarkdownInput.blockHeading(blank, at: 2) == nil, "an empty block reports no heading")
    }

    /// Backspace on an empty last block used to read an attribute one past the end of the text and
    /// take the app down with it. Nothing to handle here — it falls through to the text view.
    @Test func backspaceAtTheEnd() {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        tv.textStorage?.setAttributedString(MarkdownDocument.parse("a\n"))
        tv.setSelectedRange(NSRange(location: 2, length: 0))
        let handled = MarkdownInput.handle(#selector(NSStandardKeyBindingResponding.deleteBackward(_:)), tv)
        #expect(!handled, "backspace on an empty last block is the text view's own deletion")
    }
}
