@testable import swift_executable

/// A Container with in-memory storage, so the lookup and promotion logic can be tested
/// without an app, a window, or an Accessibility grant.
final class FakeContainer: Container {
    private enum WriteError: Error { case blocked }

    private var storage: [String: Note] = [:]
    private let ident: [String]
    private let stableFinestKey: String?
    var failingLevel: Int?
    var writes: [Int] = []

    init(path: [String], finestKey: String? = nil) {
        self.ident = path
        self.stableFinestKey = finestKey
    }

    override var path: [String] { ident }
    override var finestKey: String? { stableFinestKey }
    override func note(at level: Int) throws -> Note? { storage[key(at: level)] }
    override func write(_ note: Note, at level: Int) throws {
        writes.append(level)
        if failingLevel == level { throw WriteError.blocked }
        storage[key(at: level)] = note.isDeletion ? nil : note
    }
}
