import Foundation
import Testing

/// The stress suites' knobs, read from the environment so the everyday `swift test` stays fast
/// and skips them. `STRESS=10000 swift test --filter Stress` runs every stress test 10 000 times;
/// `STRESS_SEED=<n>` replays the exact inputs of a run that failed.
enum Stress {
    static let iterations = Int(ProcessInfo.processInfo.environment["STRESS"] ?? "") ?? 0
    static let seed = UInt64(ProcessInfo.processInfo.environment["STRESS_SEED"] ?? "") ?? .random(in: 0 ... .max)

    /// The trait every stress suite carries: off until `STRESS` asks for a number of runs.
    static var enabled: ConditionTrait {
        .enabled(if: iterations > 0, "set STRESS=<runs> to run the stress tests")
    }

    /// A generator replaying this run's seed, announced first so that even a crash can be replayed.
    static func generator() -> SeededGenerator {
        print("stress: STRESS_SEED=\(seed)")
        return SeededGenerator(seed: seed)
    }

    /// Where a failure happened, in the words needed to replay it.
    static func at(_ run: Int) -> String { "STRESS_SEED=\(seed), run \(run)" }
}
