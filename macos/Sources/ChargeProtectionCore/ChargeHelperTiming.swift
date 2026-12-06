import Foundation

public struct ChargeHelperTiming {
    public static let intervalSeconds = 5

    public static func heartbeatBucket(at timestamp: Date) -> Int {
        Int(timestamp.timeIntervalSince1970 / Double(intervalSeconds))
    }

    private var lastWarning: ContinuousClock.Instant?

    public init() {}

    public mutating func shouldWarn(
        uptimeWork: Duration,
        uptimeSleep: Duration,
        now: ContinuousClock.Instant
    ) -> Bool {
        guard uptimeWork >= .seconds(8) || uptimeWork + uptimeSleep >= .seconds(12) else { return false }
        if let lastWarning, now - lastWarning < .seconds(60) { return false }
        lastWarning = now
        return true
    }
}
