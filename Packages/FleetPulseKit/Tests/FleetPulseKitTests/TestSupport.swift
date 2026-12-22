import Foundation
import Synchronization
@testable import FleetPulseKit

/// Loads the vendored contract fixtures (`api/fixtures`, linked into this bundle as `Fixtures`).
enum Fixture {
    static func data(_ name: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            throw FixtureError.missing(name)
        }
        return try Data(contentsOf: url)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try FleetJSON.decoder().decode(T.self, from: data(name))
    }

    enum FixtureError: Error { case missing(String) }
}

func utc(_ iso: String) -> Date {
    guard let date = FleetJSON.parseDate(iso) else { fatalError("bad test date \(iso)") }
    return date
}

/// Records requests and answers from a closure, so the real URLSession is never involved.
final class StubTransport: HTTPTransport, Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (Data, Int, [String: String])

    private let requestsStore = Mutex<[URLRequest]>([])
    private let handler: Handler

    init(_ handler: @escaping Handler) { self.handler = handler }

    /// Answers every request with the same body.
    convenience init(status: Int = 200, contentType: String = "application/json", body: Data) {
        self.init { _ in (body, status, ["Content-Type": contentType]) }
    }

    var requests: [URLRequest] { requestsStore.withLock { $0 } }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requestsStore.withLock { $0.append(request) }
        let (data, status, headers) = try handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        return (data, response)
    }
}

/// A sleeper that returns immediately and throws `CancellationError` after `limit` sleeps, which is how
/// a cancelled `.task` ends the auto-refresh loop.
final class ScriptedSleeper: Sleeper, Sendable {
    private let sleeps = Mutex<[Duration]>([])
    private let limit: Int

    init(limit: Int) { self.limit = limit }

    var requested: [Duration] { sleeps.withLock { $0 } }

    func sleep(for duration: Duration) async throws {
        let count = sleeps.withLock { state -> Int in
            state.append(duration)
            return state.count
        }
        if count > limit { throw CancellationError() }
        await Task.yield()
    }
}

/// Holds a call until the test opens it.
actor Gate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func open() {
        isOpen = true
        continuation?.resume()
        continuation = nil
    }
}

/// A repository whose insight call blocks on a gate and whose other calls pass straight through.
struct GatedInsightRepository: FleetRepository {
    let base: FakeFleetRepository
    let gate: Gate

    func devices() async throws -> [Device] { try await base.devices() }
    func device(id: String) async throws -> Device { try await base.device(id: id) }
    func readings(deviceID: String, lastMinutes minutes: Int) async throws -> [Reading] {
        try await base.readings(deviceID: deviceID, lastMinutes: minutes)
    }
    func insight(deviceID: String) async throws -> Insight {
        await gate.wait()
        return try await base.insight(deviceID: deviceID)
    }
}

/// Polls on the main actor until `condition` holds. Used where a test must observe a state that exists
/// only while another task is suspended.
@MainActor
func eventually(timeout: Duration = .seconds(3), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}
