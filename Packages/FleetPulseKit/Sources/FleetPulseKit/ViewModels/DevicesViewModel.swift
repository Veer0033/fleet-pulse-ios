import Foundation
import Observation

@MainActor
@Observable
public final class DevicesViewModel {
    /// What the Devices screen should show right now.
    public enum Content: Equatable {
        case loading
        case empty
        case devices([Device])
        case failed(FleetError)
    }

    public static let defaultRefreshInterval: Duration = .seconds(30)

    public let devices: Resource<[Device]>
    public let refreshInterval: Duration

    @ObservationIgnored private let repository: any FleetRepository
    @ObservationIgnored private let sleeper: any Sleeper

    public init(
        repository: any FleetRepository,
        refreshInterval: Duration = DevicesViewModel.defaultRefreshInterval,
        sleeper: any Sleeper = SystemSleeper()
    ) {
        self.repository = repository
        self.refreshInterval = refreshInterval
        self.sleeper = sleeper
        self.devices = Resource()
    }

    public var content: Content {
        switch devices.state {
        case .idle, .loading: .loading
        case .failed(let error): .failed(error)
        case .loaded(let items): items.isEmpty ? .empty : .devices(items)
        }
    }

    public var summary: FleetSummary? { devices.value.map(FleetSummary.init) }

    /// Initial load, retry and pull to refresh all come through here.
    public func load() async {
        let repository = repository
        await devices.load { try await repository.devices() }
    }

    /// Loads once, then every `refreshInterval` until the calling task is cancelled. The Devices screen
    /// runs this from `.task`, so it stops when the screen is covered or leaves the window.
    public func run() async {
        await load()
        await AutoRefresh.run(every: refreshInterval, sleeper: sleeper) { await self.load() }
    }
}
