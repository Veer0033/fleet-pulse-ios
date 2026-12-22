import Foundation
import Testing
@testable import FleetPulseKit

@Suite("RemoteFleetRepository")
struct RepositoryTests {
    @Test func readingsAreSortedAndDeduplicated() async throws {
        let a = Reading(at: utc("2026-12-22T09:00:00Z"), temperatureC: 4.0, humidityPct: 50, batteryPct: 90, rssiDbm: -60)
        let b = Reading(at: utc("2026-12-22T09:05:00Z"), temperatureC: 5.0, humidityPct: 50, batteryPct: 90, rssiDbm: -60)
        let bRetransmitted = Reading(at: utc("2026-12-22T09:05:00Z"), temperatureC: 5.5, humidityPct: 50, batteryPct: 90, rssiDbm: -60)
        let c = Reading(at: utc("2026-12-22T09:10:00Z"), temperatureC: 6.0, humidityPct: 50, batteryPct: 90, rssiDbm: -60)
        let client = ClientStub(readings: ReadingList(deviceId: "dev-001", from: a.at, to: c.at, items: [c, b, a, bRetransmitted]))

        let readings = try await RemoteFleetRepository(client: client).readings(deviceID: "dev-001", lastMinutes: 60)

        #expect(readings.map(\.at) == [a.at, b.at, c.at])
        #expect(readings[1].temperatureC == 5.5, "the later duplicate wins")
    }

    @Test func readingsRequestUsesTheWindowAsLimit() async throws {
        let client = ClientStub(readings: ReadingList(deviceId: "dev-001", from: .now, to: .now, items: []))
        _ = try await RemoteFleetRepository(client: client).readings(deviceID: "dev-001", lastMinutes: 60)
        #expect(client.lastReadingsRequest.value?.minutes == 60)
        #expect(client.lastReadingsRequest.value?.limit == 60)
    }

    @Test func devicesAreUnwrappedFromTheEnvelope() async throws {
        let list = try Fixture.decode(DeviceList.self, "devices")
        let devices = try await RemoteFleetRepository(client: ClientStub(devices: list)).devices()
        #expect(devices == list.items)
    }
}

import Synchronization

private final class ClientStub: APIClient, Sendable {
    let devices: DeviceList?
    let readings: ReadingList?
    let lastReadingsRequest = Mutex<(minutes: Int, limit: Int)?>(nil)

    init(devices: DeviceList? = nil, readings: ReadingList? = nil) {
        self.devices = devices
        self.readings = readings
    }

    func listDevices() async throws -> DeviceList { devices! }
    func getDevice(id: String) async throws -> Device { devices!.items.first { $0.id == id }! }
    func listReadings(deviceID: String, minutes: Int, limit: Int) async throws -> ReadingList {
        lastReadingsRequest.withLock { $0 = (minutes, limit) }
        return readings!
    }
    func getInsight(deviceID: String) async throws -> Insight { fatalError("unused") }
}

extension Mutex where Value == (minutes: Int, limit: Int)? {
    var value: (minutes: Int, limit: Int)? { withLock { $0 } }
}
