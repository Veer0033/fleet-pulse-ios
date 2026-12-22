import Foundation
import Observation

@MainActor
@Observable
public final class DeviceDetailViewModel {
    public enum ChartContent: Equatable {
        case loading
        case empty
        case series(TemperatureSeries)
        case failed(FleetError)
    }

    /// Starts as the row the user tapped, so the screen has values before the first response.
    public private(set) var device: Device
    public private(set) var deviceRefreshError: FleetError?
    /// The chart and the insight load, fail and retry independently: a slow insight never blocks the chart.
    public let readings: Resource<TemperatureSeries>
    public let insight: Resource<Insight>
    public let refreshInterval: Duration

    @ObservationIgnored private let repository: any FleetRepository
    @ObservationIgnored private let sleeper: any Sleeper

    public init(
        device: Device,
        repository: any FleetRepository,
        refreshInterval: Duration = DevicesViewModel.defaultRefreshInterval,
        sleeper: any Sleeper = SystemSleeper()
    ) {
        self.device = device
        self.repository = repository
        self.refreshInterval = refreshInterval
        self.sleeper = sleeper
        self.readings = Resource()
        self.insight = Resource()
    }

    public var chart: ChartContent {
        switch readings.state {
        case .idle, .loading: .loading
        case .failed(let error): .failed(error)
        case .loaded(let series): series.isEmpty ? .empty : .series(series)
        }
    }

    /// Loads the device, readings and insight at the same time. Each publishes its result as soon as it
    /// arrives; this method returns when all three are done (which is what pull to refresh waits for).
    public func load() async {
        async let device: Void = refreshDevice()
        async let readings: Void = loadReadings()
        async let insight: Void = loadInsight()
        _ = await (device, readings, insight)
    }

    public func loadReadings() async {
        let (repository, id) = (repository, device.id)
        await readings.load {
            TemperatureSeries(readings: try await repository.readings(deviceID: id, lastMinutes: TemperatureSeries.windowMinutes))
        }
    }

    public func loadInsight() async {
        let (repository, id) = (repository, device.id)
        await insight.load { try await repository.insight(deviceID: id) }
    }

    public func run() async {
        await load()
        await AutoRefresh.run(every: refreshInterval, sleeper: sleeper) { await self.load() }
    }

    private func refreshDevice() async {
        do {
            device = try await repository.device(id: device.id)
            deviceRefreshError = nil
        } catch is CancellationError {
            // The screen went away mid-request. Nothing to report.
        } catch {
            deviceRefreshError = FleetError(error)
        }
    }
}
