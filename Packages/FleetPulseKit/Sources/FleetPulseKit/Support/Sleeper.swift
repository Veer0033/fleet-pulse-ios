import Foundation

/// A suspension point the auto-refresh loop waits on. A protocol so tests can drive the loop
/// without waiting 30 real seconds.
public protocol Sleeper: Sendable {
    func sleep(for duration: Duration) async throws
}

/// Sleeps on the real clock. Throws `CancellationError` as soon as the surrounding task is cancelled.
public struct SystemSleeper: Sleeper {
    public init() {}

    public func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}
