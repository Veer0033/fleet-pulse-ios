import Foundation

/// Operational status computed by the server (see the status rules in `api/openapi.yaml`).
public enum DeviceStatus: String, Codable, Sendable, CaseIterable {
    case ok = "OK"
    case warn = "WARN"
    case offline = "OFFLINE"
}

/// One sensor sample. Field names and units follow the contract.
public struct Reading: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: Date { at }
    public let at: Date
    public let temperatureC: Double
    public let humidityPct: Double
    public let batteryPct: Int
    public let rssiDbm: Int

    public init(at: Date, temperatureC: Double, humidityPct: Double, batteryPct: Int, rssiDbm: Int) {
        self.at = at
        self.temperatureC = temperatureC
        self.humidityPct = humidityPct
        self.batteryPct = batteryPct
        self.rssiDbm = rssiDbm
    }
}

public struct Device: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let location: String
    public let status: DeviceStatus
    public let batteryPct: Int
    public let rssiDbm: Int
    public let lastSeenAt: Date
    /// The newest reading, or `nil` if the device has never reported.
    public let latest: Reading?

    public init(
        id: String, name: String, location: String, status: DeviceStatus,
        batteryPct: Int, rssiDbm: Int, lastSeenAt: Date, latest: Reading?
    ) {
        self.id = id
        self.name = name
        self.location = location
        self.status = status
        self.batteryPct = batteryPct
        self.rssiDbm = rssiDbm
        self.lastSeenAt = lastSeenAt
        self.latest = latest
    }
}

public struct DeviceList: Codable, Sendable, Equatable {
    public let generatedAt: Date
    public let items: [Device]

    public init(generatedAt: Date, items: [Device]) {
        self.generatedAt = generatedAt
        self.items = items
    }
}

public struct ReadingList: Codable, Sendable, Equatable {
    public let deviceId: String
    public let from: Date
    public let to: Date
    public let items: [Reading]

    public init(deviceId: String, from: Date, to: Date, items: [Reading]) {
        self.deviceId = deviceId
        self.from = from
        self.to = to
        self.items = items
    }
}
