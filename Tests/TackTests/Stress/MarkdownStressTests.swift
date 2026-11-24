import Foundation
import Testing
@testable import swift_executable

@MainActor
@Suite(Stress.enabled)
struct MarkdownStressTests {
    /// Opening a note and saving it never changes what it says or how it looks, whatever markdown
    /// the file holds — typed in Tack, by hand, or by another editor.
    @Test func savingKeepsTheMeaning() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let md = rng.markdown(maxLines: 6)
            let saved = MarkdownDocument.serialize(MarkdownDocument.parse(md))
            try #require(Meaning(markdown: saved) == Meaning(markdown: md), "\(Stress.at(run)): \(md.debugDescription) -> \(saved.debugDescription)")
        }
    }

    /// The weaker promise, which must hold even where the exact round trip doesn't: once Tack has
    /// written a note, writing it again changes nothing — no note drifts a little on every save.
    @Test func savedDocumentsAreStable() throws {
        var rng = Stress.generator()
        for run in 0..<Stress.iterations {
            let once = MarkdownDocument.serialize(MarkdownDocument.parse(rng.markdown(maxLines: 6)))
            let twice = MarkdownDocument.serialize(MarkdownDocument.parse(once))
            try #require(twice == once, "\(Stress.at(run)): \(once.debugDescription) -> \(twice.debugDescription)")
        }
    }

    /// A document far longer than anyone writes by hand still makes the round trip whole.
    @Test func hugeDocumentRoundTrips() {
        var rng = Stress.generator()
        let md = rng.markdown(lines: 20_000)
        let clock = ContinuousClock()
        var round = ""
        let took = clock.measure { round = MarkdownDocument.serialize(MarkdownDocument.parse(md)) }
        print("stress: \(md.count) characters parsed and serialized in \(took)")
        #expect(MarkdownDocument.serialize(MarkdownDocument.parse(round)) == round)
    }
}
