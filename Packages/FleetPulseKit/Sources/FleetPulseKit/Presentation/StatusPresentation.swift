import Foundation

/// Semantic colour. The app maps each case to a concrete colour, so this layer stays UI-free.
public enum Tone: Sendable, Equatable {
    case good, caution, critical, neutral
}

/// How a status chip looks. Colour is never the only carrier: every status also has text and an icon.
public struct StatusPresentation: Sendable, Equatable {
    public let label: String
    public let spokenLabel: String
    public let symbolName: String
    public let tone: Tone

    public init(_ status: DeviceStatus) {
        switch status {
        case .ok:
            self.init(label: "OK", spokenLabel: "OK", symbolName: "checkmark.circle.fill", tone: .good)
        case .warn:
            self.init(label: "WARN", spokenLabel: "Warning", symbolName: "exclamationmark.triangle.fill", tone: .caution)
        case .offline:
            self.init(label: "OFFLINE", spokenLabel: "Offline", symbolName: "wifi.slash", tone: .neutral)
        }
    }

    private init(label: String, spokenLabel: String, symbolName: String, tone: Tone) {
        self.label = label
        self.spokenLabel = spokenLabel
        self.symbolName = symbolName
        self.tone = tone
    }
}

public struct SeverityPresentation: Sendable, Equatable {
    public let label: String
    public let symbolName: String
    public let tone: Tone

    public init(_ severity: InsightSeverity) {
        switch severity {
        case .info: (label, symbolName, tone) = ("Info", "info.circle.fill", .good)
        case .warning: (label, symbolName, tone) = ("Warning", "exclamationmark.triangle.fill", .caution)
        case .critical: (label, symbolName, tone) = ("Critical", "exclamationmark.octagon.fill", .critical)
        }
    }
}

/// The badge that tells the user who wrote an insight. The contract requires clients to show it.
public struct SourceBadge: Sendable, Equatable {
    public let label: String
    public let spokenLabel: String
    public let symbolName: String

    public init(_ source: InsightSource) {
        switch source {
        case .claude: (label, spokenLabel, symbolName) = ("AI", "Written by an AI model", "sparkles")
        case .rules: (label, spokenLabel, symbolName) = ("Rules", "Written by fixed rules, not an AI model", "list.bullet.clipboard")
        }
    }
}

public extension AnomalyKind {
    var symbolName: String {
        switch self {
        case .temperatureExcursion: "thermometer.high"
        case .humidity: "humidity"
        case .lowBattery: "battery.25percent"
        case .weakSignal: "cellularbars"
        case .offline: "wifi.slash"
        }
    }

    var title: String {
        switch self {
        case .temperatureExcursion: "Temperature excursion"
        case .humidity: "Humidity"
        case .lowBattery: "Low battery"
        case .weakSignal: "Weak signal"
        case .offline: "Offline"
        }
    }
}

/// Thresholds from the contract's status rules (`info.description` in `api/openapi.yaml`).
public enum Thresholds {
    public static let safeTemperatureRange: ClosedRange<Double> = 2.0...8.0
    public static let lowBatteryBelowPct = 20
    public static let weakSignalBelowDbm = -85
}

public enum SignalQuality: Sendable, Equatable, CaseIterable {
    case strong, good, fair, weak

    public init(rssiDbm: Int) {
        switch rssiDbm {
        case (-60)...: self = .strong
        case (-75)...: self = .good
        case Thresholds.weakSignalBelowDbm...: self = .fair
        default: self = .weak
        }
    }

    public var label: String {
        switch self {
        case .strong: "Strong"
        case .good: "Good"
        case .fair: "Fair"
        case .weak: "Weak"
        }
    }

    /// Fill level for `cellularbars`' variable value, 0 to 1.
    public var level: Double {
        switch self {
        case .strong: 1
        case .good: 0.75
        case .fair: 0.5
        case .weak: 0.25
        }
    }
}

public enum BatteryLevel {
    /// The closest `battery.NNpercent` SF Symbol for a percentage.
    public static func symbolName(for percent: Int) -> String {
        switch percent {
        case 88...: "battery.100percent"
        case 63...: "battery.75percent"
        case 38...: "battery.50percent"
        case 13...: "battery.25percent"
        default: "battery.0percent"
        }
    }

    public static func isLow(_ percent: Int) -> Bool { percent < Thresholds.lowBatteryBelowPct }
}
