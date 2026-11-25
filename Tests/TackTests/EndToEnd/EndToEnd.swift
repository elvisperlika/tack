import Foundation
import Testing

/// The end-to-end suites drive the installed Tack.app with the real cursor, so they never run on
/// their own: `TACK_E2E=1 swift test --filter EndToEnd`, after `./bundle.sh`, with the Mac left
/// alone while they run. They need the Accessibility permission of whatever launches them.
enum EndToEnd {
    static var enabled: ConditionTrait {
        .enabled(
            if: ProcessInfo.processInfo.environment["TACK_E2E"] != nil,
            "set TACK_E2E=1 to drive the installed Tack — it moves the real cursor")
    }

    /// Long enough for the animations started by the last move to finish.
    static func settle(_ seconds: Double = 0.6) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }
}
