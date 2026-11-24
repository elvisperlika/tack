import Testing
@testable import swift_executable

@MainActor
struct NoteFontTests {
    @Test func faces() {
        #expect(NoteFont(rawValue: "wat") == nil, "an unknown face falls back to the default")
        // Distinct faces, or the font picker would offer three identical choices.
        let faces = Set(NoteFont.allCases.map { $0.font(ofSize: 14).fontName })
        #expect(faces.count == NoteFont.allCases.count, "the three faces should differ: \(faces)")
        // Every choice is the same circle, whatever the face measures — the picker's strip is
        // laid out on that assumption.
        for face in NoteFont.allCases {
            let dot = face.dotImage(size: 16).size
            #expect(dot.width == dot.height, "\(face)'s dot should stay a circle: \(dot)")
        }
    }
}
