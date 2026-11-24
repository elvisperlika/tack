import AppKit
@testable import swift_executable

/// What a note says and how it looks — its text and the styles Tack gives it — leaving out the
/// markdown syntax that produced them. `* x` and `- x` mean the same item; `**a****b**` and
/// `**ab**` the same bold word. A save may rewrite syntax, never meaning.
struct Meaning: Equatable {
    struct Run: Equatable {
        var text: String
        var inline: String?
        var heading: Int?
        var list: String?
    }

    let runs: [Run]

    init(markdown: String) {
        let s = MarkdownDocument.parse(markdown)
        let ns = s.string as NSString
        var runs: [Run] = []
        s.enumerateAttributes(in: NSRange(location: 0, length: s.length)) { attrs, r, _ in
            let run = Run(
                text: ns.substring(with: r), inline: attrs[.tackInline] as? String,
                heading: attrs[.tackHeading] as? Int, list: attrs[.tackList] as? String)
            // Runs split on fonts and colours too; joined back, only the styles are compared.
            if let last = runs.last, last.inline == run.inline, last.heading == run.heading, last.list == run.list {
                runs[runs.count - 1].text += run.text
            } else {
                runs.append(run)
            }
        }
        self.runs = runs
    }
}
