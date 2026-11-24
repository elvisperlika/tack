import Testing
@testable import swift_executable

@MainActor
struct HotKeysTests {
    @Test func registration() {
        let keys = HotKeys()
        // ⌃⌥⇧⌘F19: nobody's shortcut, so the real Tack running alongside can't interfere.
        let f19 = KeyCombo(keyCode: 80, flags: [.control, .option, .shift, .command], key: "x")!
        #expect(keys.register(f19, for: .addNote), "a free combo registers")
        #expect(!keys.register(f19, for: .openTack), "Carbon refuses the same combo twice in one process")
        #expect(keys.register(nil, for: .addNote), "nil just drops it")
        #expect(keys.register(f19, for: .openTack), "and then the other action can take it")
        keys.register(nil, for: .openTack)
    }
}
