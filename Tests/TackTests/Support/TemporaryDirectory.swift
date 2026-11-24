import Foundation

/// A fresh, empty folder for one test. A suite keeps it as a stored property, and Swift Testing
/// makes a new suite instance for every test, so each test gets its own folder, removed after it.
final class TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}
