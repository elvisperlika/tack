import AppKit

/// The dashboard's what's-new page: one card per release, newest first, in the same grid as the
/// notes. The cards are notes to read, not to keep — not editable, no pill, and nothing here
/// ever reaches a note store. A click lifts a card so its text scrolls, as in the notes grid.
final class ReleasesView {
    /// The page, to mount in the dashboard like the notes grid.
    var view: FocusScrollView { grid.view }
    private let grid = CardGrid<CardCell>(placeholder: "No release notes in this build")

    init() {
        for release in ReleaseNotes.all(in: ReleaseNotes.folder) {
            let cell = CardCell(label: "Tack \(release.version)")
            // Always the palette's yellow, whatever colour new notes start in: what's new reads as a post-it.
            cell.card.load(Note(text: release.text, dx: 0, dy: 0, color: "FFEB73"))
            cell.card.editor.textView.isEditable = false
            cell.card.pill.role = .reader  // nothing to change on a release, so no pill ever shows
            grid.add(cell)
        }
    }
}
