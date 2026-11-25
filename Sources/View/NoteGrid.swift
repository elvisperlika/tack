import AppKit

/// Every note Tack holds, in a grid of square cards — what a note shows when it grows into the
/// Tack dashboard. Only the contents: there is no window of its own, the note *is* the window.
///
/// Each cell is a real `NoteCard`, not a picture of one: the same glass, the same markdown, the
/// same hover pill. What a cell may change is exactly what a card owns — text, colour, face —
/// so browsing the grid can never move or resize a note on the window it belongs to.
final class NoteGrid: NSObject {
    /// The scrolling grid, to mount in whatever note is showing the dashboard.
    var view: FocusScrollView { grid.view }
    private let grid = CardGrid<NoteGridCell>(placeholder: "No notes yet — add one from the menu bar.")
    private let onError: (Error) -> Void

    /// An edit made in the dashboard, as it lands — for the floating note showing the same one.
    var onLiveEdit: ((String, Note) -> Void)?
    /// A cell brought the app its note lives on to the front.
    var onReveal: (() -> Void)?

    init(onError: @escaping (Error) -> Void) {
        self.onError = onError
        super.init()
    }

    /// Put down whichever card is lifted, and end its editing — a click anywhere off the cards.
    func unfocus() { grid.unfocus() }

    /// The notes as they are on disk now. A store that can't be read keeps the cards already up
    /// rather than showing an empty page that would read as "no notes".
    func reload() {
        flush()  // a discarded cell's pending save must not land on top of what we're about to read
        let stored: [StoredNote]
        do {
            stored = try StoredNote.all()
        } catch {
            onError(error)
            return
        }
        grid.removeAll()
        stored.forEach { add(NoteGridCell(stored: $0)) }
    }

    /// A note changed in its floating window while the dashboard is up. Keystrokes arrive here
    /// undebounced, so the cell keeps pace with the typing rather than with the disk. Text, colour
    /// and face follow; the note's size doesn't matter here, where every card is the same square.
    func update(key: String, note: Note) {
        if let cell = grid.cells.first(where: { $0.key == key }) {
            guard !note.isDeletion else { return grid.remove(cell) }
            cell.apply(note)
            return
        }
        // A note made after the dashboard was opened. Showing nothing would be a quiet lie.
        guard !note.isDeletion else { return }
        add(NoteGridCell(stored: StoredNote(key: key, note: note)))
    }

    private func add(_ cell: NoteGridCell) {
        cell.onError = onError
        cell.onDelete = { [weak self] cell in self?.grid.remove(cell) }
        cell.onLiveEdit = { [weak self] key, note in
            self?.onLiveEdit?(key, note)
        }
        cell.onReveal = { [weak self] in self?.onReveal?() }
        grid.add(cell)
    }

    /// Every note key the grid shows.
    var keys: [String] { grid.cells.map(\.key) }

    /// A note changed on disk, outside Tack (nil: it was deleted there). The card shows it — or
    /// a new card appears, or the card goes — unless the user has an edit to it in flight, which
    /// wins when it lands (see Note.merge). An unchanged note leaves its card alone.
    func adoptFromDisk(key: String, note: Note?) {
        let cell = grid.cells.first { $0.key == key }
        if let cell, cell.hasPendingEdit { return }
        guard let note else {
            if cell != nil { update(key: key, note: Note(text: "", dx: 0, dy: 0)) }
            return
        }
        if cell?.currentNote == note { return }
        update(key: key, note: note)
    }

    /// Write out anything still sitting in a cell's debounce — on quit, and before a reload.
    /// Every cell is flushed even after one fails: a cell that can't save must not cost the
    /// others their edits.
    @discardableResult func flush() -> Bool {
        grid.cells.map { $0.flush() }.allSatisfy { $0 }
    }
}

/// One note in the grid, labelled with where it lives, and the saving of what is typed into it.
private final class NoteGridCell: CardCell {
    private var stored: StoredNote
    private let saver = Debouncer(delay: 0.5)  // one per cell: a shared one would cancel its peers

    var onError: (Error) -> Void = { _ in }
    var onDelete: (NoteGridCell) -> Void = { _ in }
    var onLiveEdit: (String, Note) -> Void = { _, _ in }
    var onReveal: () -> Void = {}

    var key: String { stored.key }

    /// Labelled with the app, and the window, tab or folder inside it; the full key is the tooltip.
    init(stored: StoredNote) {
        self.stored = stored
        super.init(
            label: "\(Container.scopeName(for: stored.key)) · \(Container.label(for: stored.key))",
            tooltip: stored.key)
        card.load(stored.note)
        card.onEdit = { [weak self] in self?.scheduleSave() }
        card.onDelete = { [weak self] in self?.deleteConfirmed() }
        card.pill.revealIcon = Container.revealIcon(for: stored.key)
        card.pill.onReveal = { [weak self] in
            guard let self, Container.reveal(key: key) else { return }
            onReveal()
        }
    }

    required init?(coder: NSCoder) { fatalError("not from a nib") }

    // MARK: - Saving

    /// The note as this card shows it now — what a save would write.
    var currentNote: Note { card.note(keeping: stored.note) }
    var hasPendingEdit: Bool { saver.isPending }

    private func scheduleSave() {
        let edited = currentNote  // placement comes back untouched
        onLiveEdit(stored.key, edited)  // the floating note keeps pace; the disk waits for a pause
        let stored = stored  // `stored.note` is what this card last read or wrote: the merge's "seen"
        saver.call { [weak self] in
            do {
                // Never over a newer file: see Note.merge.
                let toWrite = Note.merge(
                    mine: edited, seen: stored.note, disk: try StoredNote.load(key: stored.key))
                try stored.save(toWrite)
                self?.stored.note = toWrite
                if toWrite != edited {  // the file's words won: show them, here and on the window
                    self?.card.load(toWrite)
                    self?.onLiveEdit(stored.key, toWrite)
                }
                return true
            } catch {
                self?.onError(error)
                return false
            }
        }
    }

    @discardableResult func flush() -> Bool { saver.flush() }

    /// Adopt a version of this note that came from somewhere else — the floating window. Any
    /// pending save is dropped rather than merged: it is older than what just arrived, and one
    /// note can't be typed in two places at once.
    func apply(_ note: Note) {
        saver.cancel()
        stored.note = note
        card.load(note)
    }

    private func deleteConfirmed() {
        let deletion = card.deletion(keeping: stored.note)
        do {
            try stored.save(deletion)
        } catch {
            onError(error)
            return
        }
        saver.cancel()  // a stale delayed save must not recreate the note that just went
        onLiveEdit(stored.key, deletion)  // and its floating twin goes with it
        onDelete(self)
    }
}
