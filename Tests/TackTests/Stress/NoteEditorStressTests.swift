import AppKit
import Testing
@testable import swift_executable

@MainActor
@Suite(Stress.enabled)
struct NoteEditorStressTests {
    private static let commands = [
        #selector(NSStandardKeyBindingResponding.insertNewline(_:)),
        #selector(NSStandardKeyBindingResponding.insertTab(_:)),
        #selector(NSStandardKeyBindingResponding.deleteBackward(_:)),
        #selector(NSStandardKeyBindingResponding.deleteForward(_:)),
        #selector(NSStandardKeyBindingResponding.deleteWordBackward(_:)),
        #selector(NSStandardKeyBindingResponding.moveLeft(_:)),
        #selector(NSStandardKeyBindingResponding.moveRight(_:)),
        #selector(NSStandardKeyBindingResponding.moveUp(_:)),
        #selector(NSStandardKeyBindingResponding.moveDown(_:)),
        #selector(NSStandardKeyBindingResponding.moveToBeginningOfLine(_:)),
        #selector(NSStandardKeyBindingResponding.moveToEndOfDocument(_:)),
    ]

    /// One keystroke of a monkey at the real editor: typing, Enter, Backspace, arrows, ⌘B or ⌘I
    /// anywhere in the note, through the same delegate calls the app's text view makes.
    private func press(_ editor: NoteEditor, run: Int, _ rng: inout SeededGenerator) {
        let tv = editor.textView
        if run % 100 == 0 { editor.load(rng.markdown(maxLines: 4)) }  // a fresh note now and then keeps it short
        let length = (tv.string as NSString).length
        let start = Int.random(in: 0...length, using: &rng)
        let span = Bool.random(using: &rng) ? 0 : Int.random(in: 0...(length - start), using: &rng)
        tv.setSelectedRange(NSRange(location: start, length: span))

        switch Int.random(in: 0..<10, using: &rng) {
        case 0..<5: tv.insertText(rng.pick(SeededGenerator.inlinePieces + ["- ", "# ", "[ ] ", "\n"]), replacementRange: tv.selectedRange())
        case 5..<9: tv.doCommand(by: rng.pick(Self.commands))
        default: MarkdownInput.toggle(rng.pick([.bold, .italic, .code, .strike]), tv)
        }
    }

    /// However the keys fall, the editor never takes the app down. Nothing else is checked, so
    /// the monkey always gets through every run.
    @Test func randomEditingNeverCrashes() {
        var rng = Stress.generator()
        let editor = NoteEditor(frame: NSRect(x: 0, y: 0, width: 240, height: 200))
        for run in 0..<Stress.iterations {
            press(editor, run: run, &rng)
            _ = editor.markdown
        }
    }

    /// At every step, the note the editor saves keeps its meaning however often it is reopened
    /// and saved again.
    @Test func randomEditingKeepsTheNoteSaveable() throws {
        var rng = Stress.generator()
        let editor = NoteEditor(frame: NSRect(x: 0, y: 0, width: 240, height: 200))
        for run in 0..<Stress.iterations {
            press(editor, run: run, &rng)
            let saved = editor.markdown
            let resaved = MarkdownDocument.serialize(MarkdownDocument.parse(saved))
            try #require(
                Meaning(markdown: resaved) == Meaning(markdown: saved),
                "\(Stress.at(run)): \(saved.debugDescription) resaves as \(resaved.debugDescription)")
        }
    }
}
