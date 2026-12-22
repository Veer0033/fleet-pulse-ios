import Foundation
import FleetPulseKit

/// What the screens depend on, built once per base URL.
struct AppEnvironment {
    let repository: any FleetRepository
    let refreshInterval: Duration

    static func make(configuration: LaunchConfiguration, baseURLString: String) -> AppEnvironment {
        AppEnvironment(
            repository: makeRepository(configuration: configuration, baseURLString: baseURLString),
            refreshInterval: configuration.refreshInterval)
    }

    private static func makeRepository(configuration: LaunchConfiguration, baseURLString: String) -> any FleetRepository {
        if let scenario = configuration.scenario {
            return fake(for: scenario)
        }
        switch BaseURL.validate(baseURLString) {
        case .success(let url):
            return RemoteFleetRepository(client: URLSessionAPIClient(baseURL: url))
        case .failure:
            // A bad saved value (edited defaults, an older build) must show an error with a way out,
            // not crash or silently talk to some other host.
            return UnavailableRepository(error: .invalidBaseURL(baseURLString))
        }
    }

    static func fake(for scenario: LaunchConfiguration.Scenario) -> FakeFleetRepository {
        switch scenario {
        case .sample:
            FakeFleetRepository(data: .sample())
        case .empty:
            FakeFleetRepository(data: .empty)
        case .failFirstLoad:
            FakeFleetRepository(data: .sample(), failures: [.devices: [.transport(.cannotConnectToHost)]])
        case .slowInsight:
            FakeFleetRepository(data: .sample(), latency: [.insight: .seconds(3)])
        case .refreshFails:
            FakeFleetRepository(data: .sample(), failures: [.devices: [nil, .transport(.timedOut)]])
        }
    }
}

/// Answers every call with the same error.
struct UnavailableRepository: FleetRepository {
    let error: FleetError

    func devices() async throws -> [Device] { throw error }
    func device(id: String) async throws -> Device { throw error }
    func readings(deviceID: String, lastMinutes minutes: Int) async throws -> [Reading] { throw error }
    func insight(deviceID: String) async throws -> Insight { throw error }
}
