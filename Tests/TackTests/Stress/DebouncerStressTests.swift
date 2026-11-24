import Testing
@testable import swift_executable

@MainActor
@Suite(Stress.enabled)
struct DebouncerStressTests {
    /// However long the burst of typing, it ends in one write, of the last thing typed.
    @Test func aBurstRunsOnlyTheLastCall() async throws {
        let d = Debouncer(delay: 0.05)
        var hits: [Int] = []
        for i in 0..<Stress.iterations { d.call { hits.append(i); return true } }
        try await Task.sleep(for: .milliseconds(500))
        #expect(hits == [Stress.iterations - 1], "\(hits.count) writes for a burst of \(Stress.iterations)")
    }
}
