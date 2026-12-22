import Foundation

/// The four read operations of the contract. Everything above this layer depends on the protocol,
/// not on URLSession.
public protocol APIClient: Sendable {
    func listDevices() async throws -> DeviceList
    func getDevice(id: String) async throws -> Device
    func listReadings(deviceID: String, minutes: Int, limit: Int) async throws -> ReadingList
    func getInsight(deviceID: String) async throws -> Insight
}

/// The one method of URLSession the client needs, so tests can supply canned responses without
/// URLProtocol registration.
public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPTransport {
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await data(for: request, delegate: nil)
    }
}

public struct URLSessionAPIClient: APIClient {
    public static let requestTimeout: TimeInterval = 15

    private let baseURL: URL
    private let transport: any HTTPTransport
    private let decoder: JSONDecoder

    public init(baseURL: URL, transport: any HTTPTransport = URLSessionAPIClient.makeSession()) {
        self.baseURL = baseURL
        self.transport = transport
        self.decoder = FleetJSON.decoder()
    }

    /// An ephemeral session: no disk cache, no cookies. The data is live telemetry.
    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    public func listDevices() async throws -> DeviceList {
        try await get(path: ["v1", "devices"])
    }

    public func getDevice(id: String) async throws -> Device {
        try await get(path: ["v1", "devices", try Self.validated(deviceID: id)])
    }

    public func listReadings(deviceID: String, minutes: Int, limit: Int) async throws -> ReadingList {
        guard (1...1440).contains(minutes), (1...1440).contains(limit) else {
            throw FleetError.invalidRequest("minutes and limit must be between 1 and 1440")
        }
        return try await get(
            path: ["v1", "devices", try Self.validated(deviceID: deviceID), "readings"],
            query: [URLQueryItem(name: "minutes", value: String(minutes)), URLQueryItem(name: "limit", value: String(limit))]
        )
    }

    public func getInsight(deviceID: String) async throws -> Insight {
        try await get(path: ["v1", "devices", try Self.validated(deviceID: deviceID), "insight"])
    }

    // MARK: Internals

    /// The contract restricts ids to `dev-NNN`. Checking here keeps odd input out of the URL path.
    static func validated(deviceID: String) throws -> String {
        guard deviceID.wholeMatch(of: /dev-[0-9]{3}/) != nil else {
            throw FleetError.invalidRequest("'\(deviceID)' is not a device id")
        }
        return deviceID
    }

    func makeRequest(path: [String], query: [URLQueryItem]) -> URLRequest {
        var url = baseURL
        for component in path { url.append(path: component) }
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.requestTimeout)
        request.httpMethod = "GET"
        request.setValue("application/json, application/problem+json", forHTTPHeaderField: "Accept")
        return request
    }

    private func get<Response: Decodable & Sendable>(path: [String], query: [URLQueryItem] = []) async throws -> Response {
        let request = makeRequest(path: path, query: query)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError {
            throw FleetError.transport(error.code)
        }
        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse else {
            throw FleetError.transport(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Self.error(forStatus: http.statusCode, body: data, decoder: decoder)
        }
        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw FleetError(error)
        }
    }

    /// Prefers the server's problem details; falls back to the bare status when the body is not one.
    static func error(forStatus status: Int, body: Data, decoder: JSONDecoder) -> FleetError {
        if let problem = try? decoder.decode(Problem.self, from: body) {
            return .problem(problem)
        }
        return .unexpectedStatus(status)
    }
}
