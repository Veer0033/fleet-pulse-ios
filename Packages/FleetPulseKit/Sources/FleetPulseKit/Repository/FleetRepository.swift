import Foundation

/// What the view models need, expressed in domain terms. Implemented by `RemoteFleetRepository`
/// (real API) and `FakeFleetRepository` (previews, tests, UI tests).
public protocol FleetRepository: Sendable {
    func devices() async throws -> [Device]
    func device(id: String) async throws -> Device
    /// Readings for the last `minutes` minutes, oldest first, one per timestamp.
    func readings(deviceID: String, lastMinutes minutes: Int) async throws -> [Reading]
    func insight(deviceID: String) async throws -> Insight
}

/// Adds the normalisation the UI relies on on top of the raw API: readings are sorted and de-duplicated
/// even if a server does not honour "oldest first".
public struct RemoteFleetRepository: FleetRepository {
    private let client: any APIClient

    public init(client: any APIClient) {
        self.client = client
    }

    public func devices() async throws -> [Device] {
        try await client.listDevices().items
    }

    public func device(id: String) async throws -> Device {
        try await client.getDevice(id: id)
    }

    public func readings(deviceID: String, lastMinutes minutes: Int) async throws -> [Reading] {
        // The limit equals the window length: at most one reading per minute is ever useful on a chart
        // a phone can draw, and both values are inside the contract's 1...1440 bounds.
        let list = try await client.listReadings(deviceID: deviceID, minutes: minutes, limit: min(max(minutes, 1), 1440))
        return Self.normalised(list.items)
    }

    public func insight(deviceID: String) async throws -> Insight {
        try await client.getInsight(deviceID: deviceID)
    }

    static func normalised(_ readings: [Reading]) -> [Reading] {
        var byTimestamp: [Date: Reading] = [:]
        for reading in readings { byTimestamp[reading.at] = reading }  // last one wins
        return byTimestamp.values.sorted { $0.at < $1.at }
    }
}
