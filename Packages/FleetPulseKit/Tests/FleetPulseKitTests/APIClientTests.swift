import Foundation
import Testing
@testable import FleetPulseKit

@Suite("URLSessionAPIClient")
struct APIClientTests {
    let base = URL(string: "http://localhost:8099")!

    private func client(_ transport: StubTransport, base: URL? = nil) -> URLSessionAPIClient {
        URLSessionAPIClient(baseURL: base ?? self.base, transport: transport)
    }

    @Test func listDevicesBuildsTheRequestAndDecodes() async throws {
        let transport = StubTransport(body: try Fixture.data("devices"))
        let list = try await client(transport).listDevices()

        #expect(list.items.count == 4)
        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == "http://localhost:8099/v1/devices")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept")?.contains("application/json") == true)
        #expect(request.timeoutInterval == URLSessionAPIClient.requestTimeout)
    }

    @Test func readingsRequestCarriesWindowAndLimit() async throws {
        let transport = StubTransport(body: try Fixture.data("readings-dev-002"))
        let list = try await client(transport).listReadings(deviceID: "dev-002", minutes: 60, limit: 60)

        #expect(list.items.count == 12)
        let url = try #require(transport.requests.first?.url)
        #expect(url.path == "/v1/devices/dev-002/readings")
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(query.contains(URLQueryItem(name: "minutes", value: "60")))
        #expect(query.contains(URLQueryItem(name: "limit", value: "60")))
    }

    @Test func insightRequestPath() async throws {
        let transport = StubTransport(body: try Fixture.data("insight-dev-002"))
        let insight = try await client(transport).getInsight(deviceID: "dev-002")
        #expect(insight.severity == .warning)
        #expect(transport.requests.first?.url?.path == "/v1/devices/dev-002/insight")
    }

    @Test func baseURLWithAPathPrefixIsKept() async throws {
        let transport = StubTransport(body: try Fixture.data("devices"))
        _ = try await client(transport, base: URL(string: "https://example.test/fleet")!).listDevices()
        #expect(transport.requests.first?.url?.absoluteString == "https://example.test/fleet/v1/devices")
    }

    @Test func problemJSONBecomesATypedError() async throws {
        let transport = StubTransport(status: 404, contentType: "application/problem+json", body: try Fixture.data("problem-404"))
        await #expect(throws: FleetError.problem(try Fixture.decode(Problem.self, "problem-404"))) {
            try await client(transport).getDevice(id: "dev-999")
        }
    }

    @Test func errorWithoutProblemBodyKeepsTheStatus() async {
        let transport = StubTransport(status: 502, contentType: "text/html", body: Data("<html>Bad Gateway</html>".utf8))
        await #expect(throws: FleetError.unexpectedStatus(502)) { try await client(transport).listDevices() }
    }

    @Test func malformedSuccessBodyIsADecodingError() async {
        let transport = StubTransport(body: Data(#"{"generatedAt":"2026-12-22T10:00:00Z"}"#.utf8))
        await #expect {
            try await client(transport).listDevices()
        } throws: { error in
            guard case .decoding(let reason) = error as? FleetError else { return false }
            return reason.contains("items")
        }
    }

    @Test func urlErrorsBecomeTransportErrors() async {
        let transport = StubTransport { _ in throw URLError(.cannotConnectToHost) }
        await #expect(throws: FleetError.transport(.cannotConnectToHost)) { try await client(transport).listDevices() }
    }

    @Test func atsBlockIsReportedAsATransportError() async {
        let transport = StubTransport { _ in throw URLError(.appTransportSecurityRequiresSecureConnection) }
        await #expect(throws: FleetError.transport(.appTransportSecurityRequiresSecureConnection)) {
            try await client(transport).listDevices()
        }
    }

    @Test func cancelledRequestsSurfaceAsCancellationNotAsAnError() async {
        let transport = StubTransport { _ in throw URLError(.cancelled) }
        await #expect(throws: CancellationError.self) { try await client(transport).listDevices() }
    }

    @Test(arguments: ["", "dev-1", "dev-0001", "../admin", "dev-00a", "DEV-001", "dev-001/readings"])
    func badDeviceIdsNeverReachTheNetwork(id: String) async {
        let transport = StubTransport(body: Data())
        await #expect(throws: FleetError.self) { try await client(transport).getInsight(deviceID: id) }
        #expect(transport.requests.isEmpty)
    }

    @Test(arguments: [(0, 60), (60, 0), (1441, 60), (60, 1441), (-5, 5)])
    func outOfRangeWindowsNeverReachTheNetwork(minutes: Int, limit: Int) async {
        let transport = StubTransport(body: Data())
        await #expect(throws: FleetError.self) {
            try await client(transport).listReadings(deviceID: "dev-001", minutes: minutes, limit: limit)
        }
        #expect(transport.requests.isEmpty)
    }
}

@Suite("Error messages")
struct FleetErrorTests {
    @Test func everyCaseHasAUserFacingMessage() {
        let errors: [FleetError] = [
            .invalidBaseURL("x"), .invalidRequest("x"), .transport(.timedOut), .transport(.notConnectedToInternet),
            .problem(Problem(type: "t", title: "Title", status: 404)), .unexpectedStatus(500), .decoding("x"), .unknown("x"),
        ]
        for error in errors { #expect(!error.message.isEmpty) }
    }

    @Test func problemMessagePrefersDetailOverTitle() {
        let withDetail = FleetError.problem(Problem(type: "t", title: "Device not found", status: 404, detail: "No device with id dev-999."))
        let withoutDetail = FleetError.problem(Problem(type: "t", title: "Device not found", status: 404))
        #expect(withDetail.message == "No device with id dev-999.")
        #expect(withoutDetail.message == "Device not found")
    }

    @Test func unreachableServerSuggestsCheckingSettings() {
        #expect(FleetError.transport(.cannotConnectToHost).recovery?.contains("Settings") == true)
        #expect(FleetError.transport(.appTransportSecurityRequiresSecureConnection).recovery?.contains("https") == true)
    }

    @Test func mapsForeignErrors() {
        #expect(FleetError(URLError(.timedOut)) == .transport(.timedOut))
        #expect(FleetError(FleetError.unexpectedStatus(500)) == .unexpectedStatus(500))
        if case .decoding = FleetError(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "x"))) {} else {
            Issue.record("DecodingError should map to .decoding")
        }
    }
}
