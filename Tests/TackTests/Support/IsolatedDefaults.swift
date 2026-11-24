import Foundation

/// A preferences domain of its own for one test, so nothing reaches the real preferences; erased
/// when the test ends, the same way `TemporaryDirectory` is.
final class IsolatedDefaults {
    private let name = "tack.tests." + UUID().uuidString
    let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: name)! }

    deinit { defaults.removePersistentDomain(forName: name) }
}
