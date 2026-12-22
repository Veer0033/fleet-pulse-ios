import Testing
import FleetPulseKit
@testable import FleetPulse

@Suite("LaunchConfiguration")
struct LaunchConfigurationTests {
    @Test func noArgumentsMeansTheRealNetwork() {
        let configuration = LaunchConfiguration(arguments: ["/path/to/FleetPulse"])
        #expect(configuration.scenario == nil)
        #expect(!configuration.usesFakeData)
        #expect(!configuration.resetSettings)
        #expect(configuration.refreshInterval == .seconds(30))
    }

    @Test(arguments: LaunchConfiguration.Scenario.allCases)
    func parsesEveryScenario(scenario: LaunchConfiguration.Scenario) {
        let configuration = LaunchConfiguration(arguments: ["app", "-fakeData", scenario.rawValue])
        #expect(configuration.scenario == scenario)
        #expect(configuration.usesFakeData)
    }

    @Test func fakeDataWithoutAValueOrWithATypoFallsBackToSample() {
        #expect(LaunchConfiguration(arguments: ["app", "-fakeData"]).scenario == .sample)
        #expect(LaunchConfiguration(arguments: ["app", "-fakeData", "bogus"]).scenario == .sample)
    }

    @Test func parsesResetAndInterval() {
        let configuration = LaunchConfiguration(arguments: ["app", "-resetSettings", "-refreshIntervalSeconds", "5"])
        #expect(configuration.resetSettings)
        #expect(configuration.refreshInterval == .seconds(5))
    }

    @Test(arguments: ["0", "-3", "abc"])
    func ignoresBadIntervals(value: String) {
        #expect(LaunchConfiguration(arguments: ["app", "-refreshIntervalSeconds", value]).refreshInterval == .seconds(30))
    }
}

@Suite("AppEnvironment")
struct AppEnvironmentTests {
    @Test func aValidBaseURLUsesTheRemoteRepository() {
        let environment = AppEnvironment.make(configuration: LaunchConfiguration(), baseURLString: "http://localhost:8099")
        #expect(environment.repository is RemoteFleetRepository)
    }

    @Test(arguments: ["", "not a url", "http://example.com", "ftp://localhost"])
    func anInvalidSavedBaseURLYieldsAnErrorRepositoryNotACrash(saved: String) async {
        let environment = AppEnvironment.make(configuration: LaunchConfiguration(), baseURLString: saved)
        await #expect(throws: FleetError.invalidBaseURL(saved)) { try await environment.repository.devices() }
    }

    @Test func fakeDataIgnoresTheBaseURL() async throws {
        let configuration = LaunchConfiguration(arguments: ["app", "-fakeData", "sample"])
        let environment = AppEnvironment.make(configuration: configuration, baseURLString: "garbage")
        #expect(try await environment.repository.devices().count == 4)
    }

    @Test func failFirstLoadScenarioFailsOnceThenRecovers() async throws {
        let repository = AppEnvironment.fake(for: .failFirstLoad)
        await #expect(throws: FleetError.transport(.cannotConnectToHost)) { try await repository.devices() }
        #expect(try await repository.devices().count == 4)
    }

    @Test func refreshFailsScenarioSucceedsThenFailsThenRecovers() async throws {
        let repository = AppEnvironment.fake(for: .refreshFails)
        #expect(try await repository.devices().count == 4)
        await #expect(throws: FleetError.transport(.timedOut)) { try await repository.devices() }
        #expect(try await repository.devices().count == 4)
    }

    @Test func emptyScenarioHasNoDevices() async throws {
        #expect(try await AppEnvironment.fake(for: .empty).devices().isEmpty)
    }
}
