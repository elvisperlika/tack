import AppKit

/// Converts between stored markdown and the editor's attributed text.
/// Syntax becomes semantic attributes or list glyphs during parsing and is restored on save.
enum MarkdownDocument {

    // MARK: - Markdown -> attributed (load)

    static func parse(_ markdown: String) -> NSAttributedString {
        let s = NSTextStorage(string: markdown, attributes: MarkdownStyle.base)
        // One batch: unbatched, every edit below re-fixed attributes and notified on its own,
        // which made long notes slow to open.
        s.beginEditing()
        defer { s.endEditing() }
        // Record replacements after applying attributes because changing text shifts later ranges.
        var edits: [(NSRange, NSAttributedString)] = []

        for span in Markdown.spans(in: markdown) {
            switch span.style {
            case .inline(let style):
                s.addAttribute(.tackInline, value: style.rawValue, range: span.content)
                if style == .italic, (markdown as NSString).substring(with: span.markers[0]) == "_" {
                    s.addAttribute(.tackItalicMarker, value: "_", range: span.content)  // saved as it came
                }
                for m in span.markers { edits.append((m, NSAttributedString())) }
            case .heading(let level):
                s.addAttribute(.tackHeading, value: level, range: span.content)
                for m in span.markers { edits.append((m, NSAttributedString())) }
            case .bullet:
                if let m = span.markers.first {
                    edits.append((m, ListGlyph.bullet.marker(attributes: MarkdownStyle.base)))
                }
            case .todo(let done):
                if let m = span.markers.first {
                    let glyph = done ? ListGlyph.todoDone : ListGlyph.todoOpen
                    edits.append((m, glyph.marker(attributes: MarkdownStyle.base)))
                }
                if done { strikeThrough(s, span.content) }
            }
        }

        // Apply from the end so each replacement leaves earlier ranges valid.
        for (r, rep) in edits.sorted(by: { $0.0.location > $1.0.location }) {
            s.replaceCharacters(in: r, with: rep)
        }

        // Collect runs before mutating attributes; TextKit enumeration is not mutation-safe.
        var runs: [(NSRange, InlineStyle?, Int?)] = []
        s.enumerateAttributes(in: NSRange(location: 0, length: s.length)) { attrs, range, _ in
            let inline = (attrs[.tackInline] as? String).flatMap(InlineStyle.init)
            let heading = attrs[.tackHeading] as? Int
            if inline != nil || heading != nil { runs.append((range, inline, heading)) }
        }
        for (range, inline, heading) in runs {
            s.addAttributes(MarkdownStyle.visual(inline: inline, heading: heading), range: range)
        }
        return s
    }

    /// Shared by initial parsing and interactive checkbox toggling.
    static func strikeThrough(_ ts: NSTextStorage, _ range: NSRange) {
        ts.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        ts.addAttribute(.foregroundColor, value: MarkdownStyle.dim, range: range)
    }

    // MARK: - Attributed -> markdown (save)

    static func serialize(_ attr: NSAttributedString) -> String {
        // components(separatedBy:) preserves empty lines and a trailing newline when rejoined.
        let lines = attr.string.components(separatedBy: "\n")
        var offset = 0
        var out: [String] = []
        for line in lines {
            let len = (line as NSString).length
            out.append(serializeLine(attr, range: NSRange(location: offset, length: len)))
            offset += len + 1  // account for the removed newline
        }
        return out.joined(separator: "\n")
    }

    private static func serializeLine(_ attr: NSAttributedString, range: NSRange) -> String {
        guard range.length > 0 else { return "" }
        let ns = attr.string as NSString

        var prefix = ""
        var content = range
        if let glyph = ListGlyph.at(attr, range.location) {
            prefix = glyph.markdown
            let marker = ListGlyph.markerLength(at: range.location, in: attr)
            content = NSRange(location: range.location + marker, length: range.length - marker)
        } else if let level = attr.attribute(.tackHeading, at: range.location, effectiveRange: nil) as? Int {
            prefix = String(repeating: "#", count: level) + " "
        }

        // Re-wrap marked runs; unmarked text passes through unchanged.
        var body = ""
        attr.enumerateAttribute(.tackInline, in: content) { value, r, _ in
            guard let raw = value as? String, let style = InlineStyle(rawValue: raw) else {
                body += ns.substring(with: r)
                return
            }
            guard style == .italic else {
                body += wrap(ns.substring(with: r), style)
                return
            }
            // Italic keeps its marker run by run: `_a_*b*` is two runs that touch.
            attr.enumerateAttribute(.tackItalicMarker, in: r) { marker, sub, _ in
                body += wrap(ns.substring(with: sub), .italic, italicMarker: marker as? String ?? "*")
            }
        }
        return prefix + body
    }

    /// Emphasis is written with the spaces at its edges outside its markers: `** x**` would not
    /// read back as bold. Code is literal, so its spaces stay inside.
    private static func wrap(_ text: String, _ style: InlineStyle, italicMarker: String = "*") -> String {
        let marker: String
        switch style {
        case .code: return "`\(text)`"
        case .bold: marker = "**"
        case .italic: marker = italicMarker
        case .strike: marker = "~~"
        }
        let lead = text.prefix(while: \.isWhitespace)
        let trail = String(text.reversed().prefix(while: \.isWhitespace).reversed())
        let core = text.dropFirst(lead.count).dropLast(trail.count)
        guard !core.isEmpty else { return text }  // emphasis on bare spaces shows nothing to keep
        return lead + marker + core + marker + trail
    }
}
