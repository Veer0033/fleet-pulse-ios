import Foundation

/// Everything a row in the Devices list shows, as strings and symbols, plus the spoken description.
public struct DeviceRowPresentation: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let location: String
    public let status: StatusPresentation
    /// `nil` when the device has never reported.
    public let temperature: String?
    public let battery: String
    public let batteryIsLow: Bool
    public let batterySymbol: String
    public let signal: String
    public let signalQuality: SignalQuality
    public let lastSeen: String
    public let temperatureIsOutOfRange: Bool
    public let accessibilityLabel: String

    public init(_ device: Device, formatters: Formatters, now: Date) {
        id = device.id
        name = device.name
        location = device.location
        status = StatusPresentation(device.status)
        temperature = device.latest.map { formatters.temperature($0.temperatureC) }
        battery = formatters.battery(device.batteryPct)
        batteryIsLow = BatteryLevel.isLow(device.batteryPct)
        batterySymbol = BatteryLevel.symbolName(for: device.batteryPct)
        signal = formatters.signal(device.rssiDbm)
        signalQuality = SignalQuality(rssiDbm: device.rssiDbm)
        lastSeen = formatters.relative(device.lastSeenAt, to: now)
        temperatureIsOutOfRange = device.latest.map { !Thresholds.safeTemperatureRange.contains($0.temperatureC) } ?? false

        var parts = ["\(device.name), \(device.location)", "Status \(status.spokenLabel)"]
        if let latest = device.latest {
            parts.append("Temperature \(formatters.temperatureSpoken(latest.temperatureC))")
        } else {
            parts.append("No reading yet")
        }
        parts.append("Battery \(device.batteryPct) percent\(batteryIsLow ? ", low" : "")")
        parts.append("Signal \(signalQuality.label.lowercased())")
        if device.status == .offline { parts.append("Last seen \(formatters.relativeSpoken(device.lastSeenAt, to: now))") }
        accessibilityLabel = parts.joined(separator: ". ")
    }
}

/// How many devices are in each status, for the summary line above the list.
public struct FleetSummary: Sendable, Equatable {
    public let ok: Int
    public let warn: Int
    public let offline: Int

    public init(_ devices: [Device]) {
        ok = devices.count { $0.status == .ok }
        warn = devices.count { $0.status == .warn }
        offline = devices.count { $0.status == .offline }
    }

    public var total: Int { ok + warn + offline }

    public var text: String { "\(ok) OK, \(warn) WARN, \(offline) OFFLINE" }
}
