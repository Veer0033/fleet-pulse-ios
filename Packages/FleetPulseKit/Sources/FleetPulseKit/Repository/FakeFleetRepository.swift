import Foundation

/// The repository operations a fake can be told to delay or fail.
public enum FakeCall: Sendable, Hashable {
    case devices, device, readings, insight
}

/// Canned fleet data for previews, unit tests and UI tests. The devices mirror the vendored contract
/// fixtures; timestamps are relative to `now` so the data always looks fresh.
public struct FakeFleetData: Sendable {
    public var devices: [Device]
    public var readings: [String: [Reading]]
    public var insights: [String: Insight]

    public init(devices: [Device], readings: [String: [Reading]], insights: [String: Insight]) {
        self.devices = devices
        self.readings = readings
        self.insights = insights
    }

    public static let empty = FakeFleetData(devices: [], readings: [:], insights: [:])

    public static func sample(now: Date = .now) -> FakeFleetData {
        func minutesAgo(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        func reading(_ ago: Double, _ temperature: Double, humidity: Double, battery: Int, rssi: Int) -> Reading {
            Reading(at: minutesAgo(ago), temperatureC: temperature, humidityPct: humidity, batteryPct: battery, rssiDbm: rssi)
        }
        /// One reading every 5 minutes for the last hour, oldest first.
        func series(_ temperatures: [Double], humidity: Double, battery: Int, rssi: Int) -> [Reading] {
            temperatures.enumerated().map { index, temperature in
                reading(Double(temperatures.count - 1 - index) * 5, temperature, humidity: humidity, battery: battery, rssi: rssi)
            }
        }

        let cooler = series([4.0, 4.2, 4.1, 3.9, 4.0, 4.3, 4.2, 4.0, 3.9, 4.1, 4.2, 4.0, 4.1], humidity: 52, battery: 91, rssi: -58)
        let fridge = series([5.1, 5.0, 5.2, 5.4, 5.9, 6.4, 7.0, 7.5, 8.0, 8.4, 8.7, 8.9], humidity: 47.5, battery: 74, rssi: -63)
        let display = series([5.0, 5.1, 5.3, 5.2, 5.0, 5.1, 5.2, 5.4, 5.3, 5.2, 5.1, 5.2, 5.2], humidity: 55, battery: 14, rssi: -71)
        // The dock sensor went silent 38 minutes ago, so its series stops there.
        let dock = series([5.8, 5.9, 6.1, 6.0, 6.0], humidity: 61, battery: 63, rssi: -92).enumerated().map { index, value in
            Reading(at: minutesAgo(38 + Double(4 - index) * 5), temperatureC: value.temperatureC,
                    humidityPct: value.humidityPct, batteryPct: value.batteryPct, rssiDbm: value.rssiDbm)
        }

        func device(_ id: String, _ name: String, _ location: String, _ status: DeviceStatus, _ readings: [Reading]) -> Device {
            let latest = readings.last
            return Device(
                id: id, name: name, location: location, status: status,
                batteryPct: latest?.batteryPct ?? 0, rssiDbm: latest?.rssiDbm ?? 0,
                lastSeenAt: latest?.at ?? now, latest: latest)
        }

        let devices = [
            device("dev-001", "Walk-in Cooler A", "Kitchen", .ok, cooler),
            device("dev-002", "Vaccine Fridge", "Clinic", .warn, fridge),
            device("dev-003", "Dairy Display", "Store 12", .warn, display),
            device("dev-004", "Loading Dock Sensor", "Warehouse", .offline, dock),
        ]

        let insights: [String: Insight] = [
            "dev-001": Insight(
                deviceId: "dev-001", generatedAt: now, source: .rules, model: nil, severity: .info,
                summary: "Readings have stayed within range for the last hour.", anomalies: [], recommendedActions: []),
            "dev-002": Insight(
                deviceId: "dev-002", generatedAt: now, source: .claude, model: "claude-model-example", severity: .warning,
                summary: "Temperature has climbed from 5.1 to 8.9 C over the last hour and left the 2 to 8 C range about 10 minutes ago.",
                anomalies: [Anomaly(kind: .temperatureExcursion, detail: "Above 8.0 C since the last 10 minutes, still rising.", at: minutesAgo(10))],
                recommendedActions: [
                    "Check that the door is closed and the compressor is running.",
                    "Move temperature-sensitive stock if it is still above 8 C in 15 minutes.",
                ]),
            "dev-003": Insight(
                deviceId: "dev-003", generatedAt: now, source: .rules, model: nil, severity: .warning,
                summary: "Battery at 14 percent.",
                anomalies: [Anomaly(kind: .lowBattery, detail: "Battery at 14 percent.", at: nil)],
                recommendedActions: ["Replace the battery within the next day."]),
            "dev-004": Insight(
                deviceId: "dev-004", generatedAt: now, source: .rules, model: nil, severity: .critical,
                summary: "No reading for more than 5 minutes.",
                anomalies: [Anomaly(kind: .offline, detail: "No reading for more than 5 minutes.", at: minutesAgo(38))],
                recommendedActions: ["Check power and connectivity at the device."]),
        ]

        return FakeFleetData(
            devices: devices,
            readings: ["dev-001": cooler, "dev-002": fridge, "dev-003": display, "dev-004": dock],
            insights: insights)
    }
}

/// An in-memory repository with scriptable latency and failures. It is an actor so tests can read call
/// counts without data races.
public actor FakeFleetRepository: FleetRepository {
    public private(set) var callCounts: [FakeCall: Int] = [:]

    private var data: FakeFleetData
    private var latency: [FakeCall: Duration]
    private var failures: [FakeCall: [FleetError?]]

    /// - Parameters:
    ///   - latency: How long each call waits before answering.
    ///   - failures: One entry per call, consumed in order: an error is thrown, `nil` lets that call
    ///     succeed. Once the list is used up every call succeeds.
    public init(
        data: FakeFleetData = .sample(),
        latency: [FakeCall: Duration] = [:],
        failures: [FakeCall: [FleetError?]] = [:]
    ) {
        self.data = data
        self.latency = latency
        self.failures = failures
    }

    public func setData(_ data: FakeFleetData) { self.data = data }
    public func setLatency(_ duration: Duration, for call: FakeCall) { latency[call] = duration }
    public func queueFailures(_ errors: [FleetError], for call: FakeCall) { failures[call, default: []].append(contentsOf: errors.map { Optional($0) }) }
    public func callCount(_ call: FakeCall) -> Int { callCounts[call, default: 0] }

    public func devices() async throws -> [Device] {
        try await begin(.devices)
        return data.devices
    }

    public func device(id: String) async throws -> Device {
        try await begin(.device)
        guard let device = data.devices.first(where: { $0.id == id }) else { throw Self.notFound(id) }
        return device
    }

    public func readings(deviceID: String, lastMinutes minutes: Int) async throws -> [Reading] {
        try await begin(.readings)
        guard data.devices.contains(where: { $0.id == deviceID }) else { throw Self.notFound(deviceID) }
        let readings = data.readings[deviceID] ?? []
        guard let newest = readings.last?.at else { return [] }
        return readings.filter { newest.timeIntervalSince($0.at) <= Double(minutes) * 60 }
    }

    public func insight(deviceID: String) async throws -> Insight {
        try await begin(.insight)
        guard let insight = data.insights[deviceID] else { throw Self.notFound(deviceID) }
        return insight
    }

    private func begin(_ call: FakeCall) async throws {
        callCounts[call, default: 0] += 1
        if let delay = latency[call], delay > .zero { try await Task.sleep(for: delay) }
        if var queue = failures[call], !queue.isEmpty {
            let outcome = queue.removeFirst()
            failures[call] = queue
            if let error = outcome { throw error }
        }
    }

    private static func notFound(_ id: String) -> FleetError {
        .problem(Problem(
            type: "https://fleet-pulse.example/problems/device-not-found", title: "Device not found",
            status: 404, detail: "No device with id \(id).", instance: "/v1/devices/\(id)"))
    }
}
