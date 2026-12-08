import Foundation

/// Deterministic SplitMix64 generator — lets level generation be reproducible
/// from a seed (used by tests and by the "replay this level" path).
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        // Avoid the degenerate all-zero state.
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

public enum RandomSeed {
    /// Fresh entropy for a new level.
    public static func make() -> UInt64 {
        UInt64.random(in: UInt64.min...UInt64.max)
    }
}
