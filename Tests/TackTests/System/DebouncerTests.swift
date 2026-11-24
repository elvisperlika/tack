import Testing
@testable import swift_executable

/// The debouncer schedules on the main queue; each test awaits, which frees the main actor so
/// the scheduled block can actually run.
@MainActor
struct DebouncerTests {
    @Test func onlyTheLastCallRuns() async throws {
        let d = Debouncer(delay: 0.05)
        var hits: [Int] = []
        d.call { hits.append(1); return true }
        d.call { hits.append(2); return true }  // must cancel the first
        try await Task.sleep(for: .milliseconds(300))
        #expect(hits == [2], "only the last scheduled block should fire: \(hits)")
    }

    @Test func flushRunsThePendingCallNow() async throws {
        let d = Debouncer(delay: 0.05)
        var hits: [Int] = []
        d.call { hits.append(3); return true }
        d.flush()
        #expect(hits == [3], "flush should run the pending block immediately: \(hits)")
        try await Task.sleep(for: .milliseconds(100))
        #expect(hits == [3], "a flushed block must not run again: \(hits)")
    }

    @Test func cancelDropsThePendingCall() async throws {
        let d = Debouncer(delay: 0.05)
        var hits: [Int] = []
        d.call { hits.append(4); return true }
        d.cancel()
        try await Task.sleep(for: .milliseconds(100))
        #expect(hits.isEmpty, "cancel should drop the pending block: \(hits)")
    }

    @Test func flushRetriesFailedWork() async throws {
        let d = Debouncer(delay: 0.05)
        var attempts = 0
        d.call {
            attempts += 1
            return attempts > 1
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(attempts == 1, "the scheduled save should have failed once")
        #expect(d.flush() && attempts == 2, "flush should retry retained failed work")
    }

    @Test func pendingUntilItRuns() {
        let d = Debouncer(delay: 60)
        #expect(!d.isPending, "nothing scheduled, nothing pending")
        d.call { true }
        #expect(d.isPending, "a scheduled save is pending until it runs")
        d.flush()
        #expect(!d.isPending, "a run save is no longer pending")
    }
}
