import Foundation
import Observation

public enum LoadState<Value: Sendable>: Sendable {
    case idle
    case loading
    case loaded(Value)
    case failed(FleetError)

    public var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }
}

extension LoadState: Equatable where Value: Equatable {}

/// One independently loading piece of screen state: devices, a chart series, an insight.
///
/// Rules, in one place so every screen behaves the same:
/// - The first load shows `.loading`, then `.loaded` or `.failed`.
/// - A reload while a value is on screen keeps showing it (`isRefreshing`), and a failed reload keeps
///   it too and sets `refreshError` instead of replacing the screen with an error.
/// - If two loads overlap, only the newest one may write its result.
/// - Cancellation (the view went away, pull to refresh was released) is not an error.
@MainActor
@Observable
public final class Resource<Value: Sendable> {
    public private(set) var state: LoadState<Value> = .idle
    public private(set) var refreshError: FleetError?
    public private(set) var lastUpdated: Date?
    public private(set) var isRefreshing = false

    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date = { .now }) {
        self.now = now
    }

    public var value: Value? { state.value }

    public func load(_ fetch: () async throws -> Value) async {
        generation += 1
        let mine = generation
        let hadValue = state.value != nil
        if hadValue { isRefreshing = true } else { state = .loading }

        do {
            let value = try await fetch()
            guard mine == generation else { return }
            state = .loaded(value)
            refreshError = nil
            lastUpdated = now()
            isRefreshing = false
        } catch is CancellationError {
            guard mine == generation else { return }
            isRefreshing = false
            if !hadValue { state = .idle }
        } catch {
            guard mine == generation else { return }
            isRefreshing = false
            let failure = FleetError(error)
            if hadValue { refreshError = failure } else { state = .failed(failure) }
        }
    }
}
