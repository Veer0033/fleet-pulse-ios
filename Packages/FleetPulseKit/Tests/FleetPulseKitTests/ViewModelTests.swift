import Foundation
import Testing
@testable import FleetPulseKit

@MainActor
@Suite("DevicesViewModel")
struct DevicesViewModelTests {
    private let now = utc("2026-12-22T10:00:00Z")

    @Test func contentFollowsTheLoadLifecycle() async {
        let repository = FakeFleetRepository(data: .sample(now: now))
        let model = DevicesViewModel(repository: repository)
        #expect(model.content == .loading)

        await model.load()

        guard case .devices(let devices) = model.content else {
            Issue.record("expected devices, got \(model.content)")
            return
        }
        #expect(devices.map(\.id) == ["dev-001", "dev-002", "dev-003", "dev-004"])
        #expect(model.summary == FleetSummary(devices))
        #expect(model.summary?.text == "1 OK, 2 WARN, 1 OFFLINE")
    }

    @Test func emptyFleetIsItsOwnState() async {
        let model = DevicesViewModel(repository: FakeFleetRepository(data: .empty))
        await model.load()
        #expect(model.content == .empty)
    }

    @Test func failureThenRetrySucceeds() async {
        let error = FleetError.transport(.cannotConnectToHost)
        let repository = FakeFleetRepository(data: .sample(now: now), failures: [.devices: [error]])
        let model = DevicesViewModel(repository: repository)

        await model.load()
        #expect(model.content == .failed(error))

        await model.load()
        if case .devices(let devices) = model.content { #expect(devices.count == 4) } else { Issue.record("retry did not recover") }
        #expect(await repository.callCount(.devices) == 2)
    }

    @Test func refreshFailureKeepsTheListOnScreen() async {
        let repository = FakeFleetRepository(data: .sample(now: now))
        let model = DevicesViewModel(repository: repository)
        await model.load()

        await repository.queueFailures([.unexpectedStatus(503)], for: .devices)
        await model.load()

        if case .devices(let devices) = model.content { #expect(devices.count == 4) } else { Issue.record("list was replaced by an error") }
        #expect(model.devices.refreshError == .unexpectedStatus(503))
    }

    @Test func autoRefreshLoadsOnceThenOncePerTickAndStopsOnCancellation() async {
        let repository = FakeFleetRepository(data: .sample(now: now))
        let sleeper = ScriptedSleeper(limit: 3)
        let model = DevicesViewModel(repository: repository, refreshInterval: .seconds(30), sleeper: sleeper)

        await model.run()  // returns because the sleeper "cancels" on the 4th sleep

        #expect(await repository.callCount(.devices) == 1 + 3, "one initial load plus one per completed tick")
        #expect(sleeper.requested.count == 4)
        #expect(sleeper.requested.allSatisfy { $0 == .seconds(30) })
    }

    @Test func autoRefreshEndsPromptlyWhenTheTaskIsCancelled() async {
        let model = DevicesViewModel(repository: FakeFleetRepository(data: .sample(now: now)), refreshInterval: .seconds(30))
        let task = Task { await model.run() }
        #expect(await eventually { model.devices.value != nil })

        let started = ContinuousClock.now
        task.cancel()
        await task.value
        #expect(ContinuousClock.now - started < .seconds(2), "the 30 s sleep must be interrupted, not waited out")
    }
}

@MainActor
@Suite("DeviceDetailViewModel")
struct DeviceDetailViewModelTests {
    private let now = utc("2026-12-22T10:00:00Z")

    private func makeModel(repository: any FleetRepository, id: String = "dev-002") async throws -> DeviceDetailViewModel {
        let device = try await repository.device(id: id)
        return DeviceDetailViewModel(device: device, repository: repository)
    }

    @Test func loadsChartAndInsight() async throws {
        let model = try await makeModel(repository: FakeFleetRepository(data: .sample(now: now)))
        await model.load()

        guard case .series(let series) = model.chart else {
            Issue.record("expected a series, got \(model.chart)")
            return
        }
        #expect(series.readings.count == 13)
        #expect(model.insight.value?.source == .claude)
        #expect(model.insight.value?.severity == .warning)
    }

    @Test func aSlowInsightDoesNotHoldBackTheChart() async throws {
        let fake = FakeFleetRepository(data: .sample(now: now))
        let gate = Gate()
        let repository = GatedInsightRepository(base: fake, gate: gate)
        let model = try await makeModel(repository: repository)

        let loading = Task { await model.load() }
        let chartArrivedFirst = await eventually {
            if case .series = model.chart { true } else { false }
        }
        #expect(chartArrivedFirst)
        #expect(model.insight.state == .loading, "the insight is still outstanding while the chart is already drawn")

        await gate.open()
        await loading.value
        #expect(model.insight.value != nil)
    }

    @Test func insightFailureLeavesTheChartAlone() async throws {
        let repository = FakeFleetRepository(data: .sample(now: now), failures: [.insight: [.unexpectedStatus(500)]])
        let model = try await makeModel(repository: repository)
        await model.load()

        if case .series = model.chart {} else { Issue.record("chart should be loaded") }
        #expect(model.insight.state == .failed(.unexpectedStatus(500)))

        await model.loadInsight()  // the card's own retry
        #expect(model.insight.value != nil)
    }

    @Test func chartFailureLeavesTheInsightAlone() async throws {
        let repository = FakeFleetRepository(data: .sample(now: now), failures: [.readings: [.transport(.timedOut)]])
        let model = try await makeModel(repository: repository)
        await model.load()

        #expect(model.chart == .failed(.transport(.timedOut)))
        #expect(model.insight.value != nil)
    }

    @Test func noReadingsIsAnEmptyChart() async throws {
        var data = FakeFleetData.sample(now: now)
        data.readings["dev-002"] = []
        let model = try await makeModel(repository: FakeFleetRepository(data: data))
        await model.load()
        #expect(model.chart == .empty)
    }

    @Test func currentValuesRefreshAndSurviveAFailedRefresh() async throws {
        let fake = FakeFleetRepository(data: .sample(now: now))
        let model = try await makeModel(repository: fake)
        let before = model.device

        var data = FakeFleetData.sample(now: now)
        data.devices = data.devices.map { device in
            guard device.id == "dev-002" else { return device }
            return Device(id: device.id, name: device.name, location: device.location, status: .ok,
                          batteryPct: 50, rssiDbm: device.rssiDbm, lastSeenAt: device.lastSeenAt, latest: device.latest)
        }
        await fake.setData(data)
        await model.load()
        #expect(model.device.status == .ok)
        #expect(model.device != before)

        await fake.queueFailures([.transport(.timedOut)], for: .device)
        await model.load()
        #expect(model.device.status == .ok, "the last good values stay on screen")
        #expect(model.deviceRefreshError == .transport(.timedOut))
    }

    @Test func detailAutoRefreshReloadsEverything() async throws {
        let fake = FakeFleetRepository(data: .sample(now: now))
        let device = try await fake.device(id: "dev-001")
        let model = DeviceDetailViewModel(device: device, repository: fake, sleeper: ScriptedSleeper(limit: 2))
        await model.run()
        #expect(await fake.callCount(.readings) == 3)
        #expect(await fake.callCount(.insight) == 3)
    }
}
