import Foundation
import Testing
@testable import FleetPulseKit

@Suite("Contract decoding")
struct DecodingTests {
    @Test func devicesFixtureDecodes() throws {
        let list = try Fixture.decode(DeviceList.self, "devices")
        #expect(list.items.map(\.id) == ["dev-001", "dev-002", "dev-003", "dev-004"])
        #expect(list.items.map(\.status) == [.ok, .warn, .warn, .offline])
        #expect(list.generatedAt == utc("2026-12-22T10:00:00Z"))

        let fridge = try #require(list.items.first { $0.id == "dev-002" })
        #expect(fridge.name == "Vaccine Fridge")
        #expect(fridge.location == "Clinic")
        #expect(fridge.latest?.temperatureC == 8.9)
        #expect(fridge.latest?.humidityPct == 47.5)
        #expect(fridge.batteryPct == 74)
        #expect(fridge.rssiDbm == -63)

        let dock = try #require(list.items.last)
        #expect(dock.lastSeenAt == utc("2026-12-22T09:22:00Z"))
    }

    @Test func readingsFixtureDecodesOldestFirst() throws {
        let list = try Fixture.decode(ReadingList.self, "readings-dev-002")
        #expect(list.deviceId == "dev-002")
        #expect(list.items.count == 12)
        #expect(list.items.first?.temperatureC == 5.1)
        #expect(list.items.last?.temperatureC == 8.9)
        #expect(list.items.map(\.at) == list.items.map(\.at).sorted())
    }

    @Test func insightFixtureDecodesWithNullModel() throws {
        let insight = try Fixture.decode(Insight.self, "insight-dev-002")
        #expect(insight.source == .rules)
        #expect(insight.model == nil)
        #expect(insight.severity == .warning)
        #expect(insight.anomalies.count == 1)
        #expect(insight.anomalies[0].kind == .temperatureExcursion)
        #expect(insight.anomalies[0].at == utc("2026-12-22T09:50:00Z"))
        #expect(insight.recommendedActions.count == 2)
    }

    @Test func problemFixtureDecodes() throws {
        let problem = try Fixture.decode(Problem.self, "problem-404")
        #expect(problem.status == 404)
        #expect(problem.title == "Device not found")
        #expect(problem.detail == "No device with id dev-999.")
        #expect(problem.instance == "/v1/devices/dev-999")
    }

    @Test func deviceWithNullLatestDecodes() throws {
        let json = """
        {"id":"dev-009","name":"New","location":"Lab","status":"OFFLINE","batteryPct":100,"rssiDbm":-50,
         "lastSeenAt":"2026-12-22T10:00:00Z","latest":null}
        """
        let device = try FleetJSON.decoder().decode(Device.self, from: Data(json.utf8))
        #expect(device.latest == nil)
    }

    @Test func anomalyWithNullOrMissingTimeDecodes() throws {
        let nullAt = try FleetJSON.decoder().decode(Anomaly.self, from: Data(#"{"kind":"low_battery","detail":"x","at":null}"#.utf8))
        let missingAt = try FleetJSON.decoder().decode(Anomaly.self, from: Data(#"{"kind":"offline","detail":"x"}"#.utf8))
        #expect(nullAt.at == nil)
        #expect(missingAt.at == nil)
    }

    @Test func unknownStatusIsADecodingError() {
        let json = """
        {"id":"dev-009","name":"N","location":"L","status":"ASLEEP","batteryPct":1,"rssiDbm":-50,
         "lastSeenAt":"2026-12-22T10:00:00Z","latest":null}
        """
        #expect(throws: DecodingError.self) { try FleetJSON.decoder().decode(Device.self, from: Data(json.utf8)) }
    }

    @Test(arguments: [
        ("2026-12-22T10:00:00Z", 1_797_933_600.0),
        ("2026-12-22T10:00:00.250Z", 1_797_933_600.25),
        ("2026-12-22T15:30:00+05:30", 1_797_933_600.0),
        ("2026-12-22T05:00:00-05:00", 1_797_933_600.0),
    ])
    func acceptsIso8601Variants(text: String, expected: Double) throws {
        let date = try #require(FleetJSON.parseDate(text))
        #expect(abs(date.timeIntervalSince1970 - expected) < 0.001)
    }

    @Test(arguments: ["2026-12-22", "2026-12-22T10:00:00", "2026-12-22 10:00:00Z", "yesterday", ""])
    func rejectsNonDateTimes(text: String) {
        #expect(FleetJSON.parseDate(text) == nil)
    }

    @Test func encodesDatesWithoutFractionalSeconds() throws {
        let reading = Reading(at: utc("2026-12-22T10:00:00.750Z"), temperatureC: 4.1, humidityPct: 52, batteryPct: 91, rssiDbm: -58)
        let text = String(decoding: try FleetJSON.encoder().encode(reading), as: UTF8.self)
        #expect(text.contains(#""at":"2026-12-22T10:00:00Z""#))
    }
}
