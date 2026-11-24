import AppKit

/// A block is a paragraph. Pure ranges, so the tests can walk them without a text view.
enum Blocks {
    /// The block holding `loc`, its trailing newline included.
    static func range(in text: NSString, at loc: Int) -> NSRange {
        text.lineRange(for: NSRange(location: min(max(0, loc), text.length), length: 0))
    }

    /// The block above (`delta < 0`) or below, or nil at the document's ends.
    static func step(from block: NSRange, by delta: Int, in text: NSString) -> NSRange? {
        if delta < 0 {
            guard block.location > 0 else { return nil }
            return range(in: text, at: block.location - 1)
        }
        let after = block.location + block.length
        guard after < text.length else { return nil }
        return range(in: text, at: after)
    }

    /// Where the caret lands when you step into a block: after its text, before its newline.
    static func contentEnd(_ block: NSRange, in text: NSString) -> Int {
        let end = min(block.location + block.length, text.length)
        return text.substring(with: block).hasSuffix("\n") ? end - 1 : end
    }
}

/// Live "type markdown, get formatting" rules for the rich note editor. Every mutation goes
/// through shouldChangeText/didChangeText so undo and the change notification fire. Stateless —
/// the text view is the state.
enum MarkdownInput {

    /// After an edit: if an inline pattern just closed at the caret, consume its markers and style
    /// the content. Returns true if it changed the text.
    @discardableResult
    static func autoformat(_ tv: NSTextView) -> Bool {
        guard let ts = tv.textStorage else { return false }
        let sel = tv.selectedRange()
        guard sel.length == 0, sel.location > 0 else { return false }
        let ns = ts.string as NSString
        let line = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let caretInLine = sel.location - line.location

        guard let hit = Markdown.inlineClosingAt(caretInLine, in: ns.substring(with: line))
        else { return false }
        let matchAbs = NSRange(location: line.location + hit.range.location, length: hit.range.length)
        let delim = (hit.style == .bold || hit.style == .strike) ? 2 : 1
        let contentAbs = NSRange(location: matchAbs.location + delim, length: matchAbs.length - 2 * delim)
        guard contentAbs.length > 0 else { return false }
        let content = ns.substring(with: contentAbs)

        guard tv.shouldChangeText(in: matchAbs, replacementString: content) else { return false }
        let attrs = MarkdownStyle.attributes(inline: hit.style, heading: headingLevel(ts, at: matchAbs.location))
        ts.replaceCharacters(in: matchAbs, with: NSAttributedString(string: content, attributes: attrs))
        tv.didChangeText()
        tv.setSelectedRange(NSRange(location: matchAbs.location + (content as NSString).length, length: 0))
        return true
    }

    /// After an edit: if the caret line is exactly `#`..`###` + space, turn it into a heading —
    /// consume the prefix, mark the (possibly empty) line. Returns true if it changed the text.
    @discardableResult
    static func headingRule(_ tv: NSTextView) -> Bool {
        guard let ts = tv.textStorage else { return false }
        let sel = tv.selectedRange()
        guard sel.length == 0 else { return false }
        let ns = ts.string as NSString
        let line = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let prefixLen = sel.location - line.location
        guard (2...4).contains(prefixLen) else { return false }  // "# " .. "### "
        let prefix = ns.substring(with: NSRange(location: line.location, length: prefixLen))
        guard let m = headingPrefix.firstMatch(
            in: prefix, range: NSRange(location: 0, length: (prefix as NSString).length))
        else { return false }
        let level = m.range(at: 1).length

        let del = NSRange(location: line.location, length: prefixLen)
        guard tv.shouldChangeText(in: del, replacementString: "") else { return false }
        ts.deleteCharacters(in: del)
        tv.didChangeText()

        let ns2 = ts.string as NSString
        let lineNow = ns2.lineRange(for: NSRange(location: line.location, length: 0))
        let contentLen = lineNow.length - (ns2.substring(with: lineNow).hasSuffix("\n") ? 1 : 0)
        if contentLen > 0 {
            setHeading(level, ts, NSRange(location: lineNow.location, length: contentLen))
        }
        tv.typingAttributes = MarkdownStyle.attributes(inline: nil, heading: level)
        tv.setSelectedRange(NSRange(location: line.location, length: 0))
        return true
    }

    /// After an edit: if the caret line is `- `/`* ` (bullet) or `[]`/`[ ]`/`[x]` + space (todo),
    /// swap the prefix for its rendered glyph. `[]` rather than `- [ ]` is the trigger so it doesn't
    /// collide with the bullet rule firing first. Returns true if it changed the text.
    @discardableResult
    static func listRule(_ tv: NSTextView) -> Bool {
        guard let ts = tv.textStorage else { return false }
        let sel = tv.selectedRange()
        guard sel.length == 0 else { return false }
        let ns = ts.string as NSString
        let line = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let prefixLen = sel.location - line.location
        guard (2...4).contains(prefixLen) else { return false }  // "- " .. "[ ] "
        let prefix = ns.substring(with: NSRange(location: line.location, length: prefixLen))

        let glyph: ListGlyph
        if bulletPrefix.firstMatch(in: prefix, range: whole(prefix)) != nil {
            glyph = ListGlyph.bullet
        } else if let m = todoPrefix.firstMatch(in: prefix, range: whole(prefix)) {
            let inner = (prefix as NSString).substring(with: m.range(at: 1)).lowercased()
            glyph = inner == "x" ? ListGlyph.todoDone : ListGlyph.todoOpen
        } else {
            return false
        }

        let del = NSRange(location: line.location, length: prefixLen)
        let marker = glyph.marker(attributes: MarkdownStyle.base)
        guard tv.shouldChangeText(in: del, replacementString: marker.string) else { return false }
        ts.replaceCharacters(in: del, with: marker)
        tv.didChangeText()
        tv.setSelectedRange(NSRange(location: line.location + marker.length, length: 0))
        tv.typingAttributes = MarkdownStyle.base
        return true
    }

    /// Command interception for the text view delegate: Enter continues or exits a list (else starts
    /// a fresh body line); Backspace at a list/heading start turns it back into body. True if handled.
    static func handle(_ selector: Selector, _ tv: NSTextView) -> Bool {
        switch selector {
        case #selector(NSStandardKeyBindingResponding.insertNewline(_:)): return newline(tv)
        case #selector(NSStandardKeyBindingResponding.deleteBackward(_:)): return backspace(tv)
        default: return false
        }
    }

    /// The heading level of the block (the paragraph) holding `loc`, or nil for a body block —
    /// and for an empty one, which has no character to carry the mark. Read from the block's first
    /// character rather than the caret's neighbour: at a block's start that neighbour is the
    /// *previous* block's newline, which is how typing at the head of a heading lost its style.
    static func blockHeading(_ text: NSAttributedString, at loc: Int) -> Int? {
        let ns = text.string as NSString
        guard loc <= ns.length else { return nil }
        let line = ns.lineRange(for: NSRange(location: loc, length: 0))
        let contentLen = line.length - (ns.substring(with: line).hasSuffix("\n") ? 1 : 0)
        guard contentLen > 0 else { return nil }
        return text.attribute(.tackHeading, at: line.location, effectiveRange: nil) as? Int
    }

    /// The caret moved: the block it landed in owns the style from here on. Only the block half is
    /// restored — the inline half stays as AppKit inherited it, so ⌘B then typing still bolds.
    /// An empty block is left alone: a just-typed `# ` has no text yet to read the level back from.
    static func syncTypingToBlock(_ tv: NSTextView) {
        guard let ts = tv.textStorage, tv.selectedRange().length == 0 else { return }
        let sel = tv.selectedRange()
        let ns = ts.string as NSString
        let line = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let contentLen = line.length - (ns.substring(with: line).hasSuffix("\n") ? 1 : 0)
        guard contentLen > 0 else { return }
        let inline = (tv.typingAttributes[.tackInline] as? String).flatMap(InlineStyle.init)
        tv.typingAttributes = MarkdownStyle.attributes(
            inline: inline, heading: blockHeading(ts, at: sel.location))
    }

    /// ⌘B / ⌘I: toggle an inline style on the selection, or on the next-typed text if none.
    static func toggle(_ style: InlineStyle, _ tv: NSTextView) {
        guard let ts = tv.textStorage else { return }
        let sel = tv.selectedRange()
        if sel.length == 0 {
            let cur = (tv.typingAttributes[.tackInline] as? String).flatMap(InlineStyle.init)
            let next: InlineStyle? = (cur == style) ? nil : style
            tv.typingAttributes = MarkdownStyle.attributes(
                inline: next, heading: tv.typingAttributes[.tackHeading] as? Int)
            return
        }
        guard tv.shouldChangeText(in: sel, replacementString: nil) else { return }
        let next: InlineStyle? = wholeSelectionHas(ts, sel, style) ? nil : style
        ts.beginEditing()
        // A strike draws with an attribute of its own, which the style replacing it won't clear.
        ts.enumerateAttribute(.tackInline, in: sel) { value, r, _ in
            if value as? String == InlineStyle.strike.rawValue {
                ts.removeAttribute(.strikethroughStyle, range: r)
            }
        }
        // Per heading-run, so a heading keeps its level while its inline style toggles.
        ts.enumerateAttribute(.tackHeading, in: sel) { value, r, _ in
            restyle(ts, r, inline: next, heading: value as? Int)
        }
        ts.endEditing()
        tv.didChangeText()
    }

    // MARK: - helpers

    private static let headingPrefix = try! NSRegularExpression(pattern: "^(#{1,3}) $")
    private static let bulletPrefix = try! NSRegularExpression(pattern: "^([-*]) $")
    private static let todoPrefix = try! NSRegularExpression(pattern: "^\\[([ xX]?)\\] $")

    private static func whole(_ s: String) -> NSRange { NSRange(location: 0, length: (s as NSString).length) }

    /// Enter inside a list item continues it (empty item exits the list); elsewhere it starts a
    /// fresh body line. Either way the new line is body — it never inherits a heading.
    private static func newline(_ tv: NSTextView) -> Bool {
        guard let ts = tv.textStorage else { return false }
        let sel = tv.selectedRange()
        let ns = ts.string as NSString
        let line = ns.lineRange(for: NSRange(location: sel.location, length: 0))

        if let glyph = ListGlyph.at(ts, line.location) {
            let lineText = ns.substring(with: line)
            let marker = ListGlyph.markerLength(at: line.location, in: ts)
            let contentLen = line.length - marker - (lineText.hasSuffix("\n") ? 1 : 0)
            if contentLen <= 0 {  // empty item: Enter drops the marker and leaves a body line
                return replace(tv, NSRange(location: line.location, length: marker), "", caret: line.location)
            }
            // Continue the list; a todo continues as an open box, not a copy of a ticked one.
            let next = glyph == .bullet ? ListGlyph.bullet : ListGlyph.todoOpen
            let insertion = NSMutableAttributedString(string: "\n", attributes: MarkdownStyle.base)
            insertion.append(next.marker(attributes: MarkdownStyle.base))
            return replace(tv, sel, insertion, caret: sel.location + insertion.length)
        }
        return replace(tv, sel, "\n", caret: sel.location + 1)
    }

    /// Backspace at a list item's content start drops the marker; at a heading's start it un-headings.
    /// Anything else falls through to the text view's own deletion.
    private static func backspace(_ tv: NSTextView) -> Bool {
        guard let ts = tv.textStorage else { return false }
        let sel = tv.selectedRange()
        guard sel.length == 0 else { return false }
        let ns = ts.string as NSString
        let line = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let lineText = ns.substring(with: line)

        let marker = ListGlyph.markerLength(at: line.location, in: ts)
        if marker > 0, sel.location == line.location + marker {
            return replace(tv, NSRange(location: line.location, length: marker), "", caret: line.location)
        }
        // headingLevel, not a bare attribute read: an empty last block starts at the very end of
        // the text, where there is no character to read and the raw call raises out of range.
        if sel.location == line.location, let level = headingLevel(ts, at: line.location), level > 0 {
            let contentLen = line.length - (lineText.hasSuffix("\n") ? 1 : 0)
            let range = NSRange(location: line.location, length: contentLen)
            guard tv.shouldChangeText(in: range, replacementString: nil) else { return true }
            setHeading(nil, ts, range)
            tv.didChangeText()
            tv.typingAttributes = MarkdownStyle.base
            return true
        }
        return false
    }

    /// Replace `range` with base-styled `text`, register undo, put the caret at `caret`, and reset
    /// typing to body — the shared spine of the Enter/Backspace list edits.
    @discardableResult
    private static func replace(_ tv: NSTextView, _ range: NSRange, _ text: String, caret: Int) -> Bool {
        replace(
            tv, range, NSAttributedString(string: text, attributes: MarkdownStyle.base), caret: caret)
    }

    @discardableResult
    private static func replace(
        _ tv: NSTextView, _ range: NSRange, _ text: NSAttributedString, caret: Int
    ) -> Bool {
        guard let ts = tv.textStorage else { return false }
        guard tv.shouldChangeText(in: range, replacementString: text.string) else { return true }
        ts.replaceCharacters(in: range, with: text)
        tv.didChangeText()
        // Body first, then move: the selection change runs `syncTypingToBlock`, so an Enter that
        // *splits* a heading keeps typing in that heading while one that opens an empty block below
        // it (nothing to read a level from) stays body.
        tv.typingAttributes = MarkdownStyle.base
        tv.setSelectedRange(NSRange(location: caret, length: 0))
        return true
    }

    /// Dress `range` in one inline style and one block level, touching only what a style owns.
    /// Never `setAttributes`: that replaces *everything* on the range, and a list marker is an
    /// attachment plus a `.tackList` mark — ⌘B over a list used to erase its bullets and boxes.
    private static func restyle(_ ts: NSTextStorage, _ range: NSRange, inline: InlineStyle?, heading: Int?) {
        var look = MarkdownStyle.visual(inline: inline, heading: heading)
        look[.foregroundColor] = nil  // a ticked todo keeps its dimmed text
        ts.addAttributes(look, range: range)
        mark(ts, .tackInline, inline?.rawValue, range)
        mark(ts, .tackHeading, heading, range)
        ts.removeAttribute(.tackItalicMarker, range: range)  // the user's style is written in Tack's own form
    }

    private static func mark(_ ts: NSTextStorage, _ key: NSAttributedString.Key, _ value: Any?, _ range: NSRange) {
        if let value { ts.addAttribute(key, value: value, range: range) } else { ts.removeAttribute(key, range: range) }
    }

    /// Make `range` a heading, or body for nil, keeping the bold, italic and code runs inside it.
    private static func setHeading(_ level: Int?, _ ts: NSTextStorage, _ range: NSRange) {
        ts.enumerateAttribute(.tackInline, in: range) { value, r, _ in
            restyle(ts, r, inline: (value as? String).flatMap(InlineStyle.init), heading: level)
        }
    }

    private static func headingLevel(_ ts: NSTextStorage, at loc: Int) -> Int? {
        guard loc < ts.length else { return nil }
        return ts.attribute(.tackHeading, at: loc, effectiveRange: nil) as? Int
    }

    private static func wholeSelectionHas(_ ts: NSTextStorage, _ range: NSRange, _ style: InlineStyle) -> Bool {
        var all = true
        ts.enumerateAttribute(.tackInline, in: range) { value, _, stop in
            if (value as? String) != style.rawValue {
                all = false
                stop.pointee = true
            }
        }
        return all
    }
}
