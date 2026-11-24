import Testing
@testable import swift_executable

@MainActor
struct AppDelegateTests {
    /// Saving an empty note removes it from the file; the disk sync must not read that as a
    /// deletion from outside and take the note off the screen.
    @Test func emptyNoteSurvivesItsOwnSave() {
        let fresh = Note(text: "", dx: 10, dy: 10)
        #expect(!AppDelegate.deletedElsewhere(seen: fresh), "a new, still empty note stays up")
        let written = Note(text: "words", dx: 10, dy: 10)
        #expect(AppDelegate.deletedElsewhere(seen: written), "a note with words that left the file goes")
        #expect(AppDelegate.deletedElsewhere(seen: nil), "nothing known about it: the file decides")
    }

    @Test func trackingBacksOff() {
        #expect((0..<30).allSatisfy(AppDelegate.samples), "a window that just moved is read every frame")
        let idle = (30..<90).filter(AppDelegate.samples).count
        #expect(idle == 10, "a still window is read one frame in six: \(idle)")
    }
}
