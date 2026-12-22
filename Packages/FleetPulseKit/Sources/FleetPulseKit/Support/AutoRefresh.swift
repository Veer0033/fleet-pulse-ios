import Foundation

public enum AutoRefresh {
    /// Calls `perform` every `interval` until the surrounding task is cancelled. The first call happens
    /// after one interval: callers do their initial load themselves.
    @MainActor
    public static func run(every interval: Duration, sleeper: any Sleeper, perform: () async -> Void) async {
        while !Task.isCancelled {
            do { try await sleeper.sleep(for: interval) } catch { return }
            if Task.isCancelled { return }
            await perform()
        }
    }
}
