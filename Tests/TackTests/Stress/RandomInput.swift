import Foundation
@testable import swift_executable

/// Random values shaped like what Tack meets in real use, and like what has broken text and
/// file handling before.
extension SeededGenerator {
    mutating func pick<T>(_ choices: [T]) -> T { choices.randomElement(using: &self)! }

    /// Multi-scalar emoji, combining marks, right-to-left runs, JSON's escapes, control characters,
    /// a line separator, the attachment character list markers become, and markdown's own markers.
    static let textPieces = [
        "a", "Z", "7", " ", "  ", "\n", "\t", "é", "e\u{301}", "ß", "中文", "שלום", "🙂", "👩‍👩‍👧", "🇮🇹",
        "\"", "\\", "/", "{", "}", "|", "\u{0}", "\u{7}", "\u{FFFC}", "\u{2028}",
        "#", "- ", "*", "**", "_", "`", "~~", "[ ]", "[x]",
    ]

    /// What a person types inside a markdown line: words, spaces and every inline marker,
    /// balanced or not.
    static let inlinePieces = ["milk", "a", " ", "  ", "é", "🙂", "**", "*", "_", "`", "~~", "[", "]", "\\", "x"]

    /// How a markdown line can start: plain, every rule the editor knows, other editors' forms of
    /// them, and near misses that are just text.
    static let linePrefixes = [
        "", "", "", "# ", "## ", "### ", "#### ", "#", "- ", "- [ ] ", "- [x] ", "- [X] ", "-",
        "* ", "* [ ] ", "  - ", "1. ", "> ",
    ]

    mutating func text(pieces: Int) -> String {
        (0..<pieces).map { _ in pick(Self.textPieces) }.joined()
    }

    mutating func text(maxPieces: Int) -> String {
        text(pieces: Int.random(in: 0...maxPieces, using: &self))
    }

    mutating func markdown(lines: Int) -> String {
        (0..<lines).map { _ in
            let prefix = pick(Self.linePrefixes)
            let words = Int.random(in: 0...8, using: &self)
            return prefix + (0..<words).map { _ in pick(Self.inlinePieces) }.joined()
        }.joined(separator: "\n")
    }

    mutating func markdown(maxLines: Int) -> String {
        markdown(lines: Int.random(in: 0...maxLines, using: &self))
    }

    /// A coordinate a window can have: whole or half points, the only values a Retina frame takes.
    mutating func halfPoints(in range: ClosedRange<Double> = -10_000...10_000) -> Double {
        (Double.random(in: range, using: &self) * 2).rounded() / 2
    }

    /// A note any caller could hand a store: any text — empty is a deletion — placed anywhere a
    /// window could put it, with or without each optional field.
    mutating func note() -> Note {
        let color = Bool.random(using: &self) ? String(format: "%06X", Int.random(in: 0...0xFFFFFF, using: &self)) : nil
        let font = Bool.random(using: &self) ? pick(NoteFont.allCases).rawValue : nil
        let w = Bool.random(using: &self) ? halfPoints(in: 1...5000) : nil
        let h = Bool.random(using: &self) ? halfPoints(in: 1...5000) : nil
        return Note(
            text: text(maxPieces: 40), dx: halfPoints(), dy: halfPoints(), color: color, font: font, w: w, h: h)
    }

    /// Damage the way disks, sync tools and half-finished writes do: cut short, a byte flipped,
    /// junk spliced in, or the whole file replaced by noise.
    mutating func damage(_ bytes: inout [UInt8]) {
        switch Int.random(in: 0..<4, using: &self) {
        case 0:
            bytes.removeLast(Int.random(in: 1...bytes.count, using: &self))
        case 1:
            let i = Int.random(in: bytes.indices, using: &self)
            bytes[i] ^= UInt8.random(in: 1...255, using: &self)
        case 2:
            let junk = (0..<Int.random(in: 1...16, using: &self)).map { _ in UInt8.random(in: 0...255, using: &self) }
            let at = Int.random(in: 0...bytes.count, using: &self)
            bytes.insert(contentsOf: junk, at: at)
        default:
            bytes = (0..<Int.random(in: 0...64, using: &self)).map { _ in UInt8.random(in: 0...255, using: &self) }
        }
    }
}
