import Foundation

/// Who wrote the insight: a model (`claude`) or the deterministic fallback (`rules`).
public enum InsightSource: String, Codable, Sendable, CaseIterable {
    case claude
    case rules
}

public enum InsightSeverity: String, Codable, Sendable, CaseIterable, Comparable {
    case info
    case warning
    case critical

    private var rank: Int {
        switch self {
        case .info: 0
        case .warning: 1
        case .critical: 2
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

public enum AnomalyKind: String, Codable, Sendable, CaseIterable {
    case temperatureExcursion = "temperature_excursion"
    case humidity
    case lowBattery = "low_battery"
    case weakSignal = "weak_signal"
    case offline
}

public struct Anomaly: Codable, Sendable, Equatable, Hashable {
    public let kind: AnomalyKind
    public let detail: String
    /// When it started, if the server knows.
    public let at: Date?

    public init(kind: AnomalyKind, detail: String, at: Date?) {
        self.kind = kind
        self.detail = detail
        self.at = at
    }
}

public struct Insight: Codable, Sendable, Equatable {
    public let deviceId: String
    public let generatedAt: Date
    public let source: InsightSource
    /// Model id when `source` is `.claude`, otherwise `nil`.
    public let model: String?
    public let severity: InsightSeverity
    public let summary: String
    public let anomalies: [Anomaly]
    public let recommendedActions: [String]

    public init(
        deviceId: String, generatedAt: Date, source: InsightSource, model: String?,
        severity: InsightSeverity, summary: String, anomalies: [Anomaly], recommendedActions: [String]
    ) {
        self.deviceId = deviceId
        self.generatedAt = generatedAt
        self.source = source
        self.model = model
        self.severity = severity
        self.summary = summary
        self.anomalies = anomalies
        self.recommendedActions = recommendedActions
    }
}
