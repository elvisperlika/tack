import Foundation
import Testing
@testable import swift_executable

@MainActor
struct TerminalContainerTests {
    /// A script that doesn't compile fails every poll without a word, and that app's notes never
    /// show. Compiling sends the app nothing.
    @Test func ttyScriptCompiles() {
        var error: NSDictionary?
        let compiled = TerminalContainer.ttyScript?.compileAndReturnError(&error) == true
        #expect(compiled, "the Terminal script must compile: \(error ?? [:])")
    }
}
