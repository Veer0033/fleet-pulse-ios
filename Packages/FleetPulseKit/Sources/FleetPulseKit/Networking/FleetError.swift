import Foundation

/// Every failure the data layer can report. Views and view models only ever see this type.
public enum FleetError: Error, Equatable, Sendable {
    /// The configured base URL could not be used (see `BaseURL.validate`).
    case invalidBaseURL(String)
    /// The request was rejected locally before it was sent (for example a malformed device id).
    case invalidRequest(String)
    /// The request never produced an HTTP response.
    case transport(URLError.Code)
    /// The server answered with RFC 9457 problem details.
    case problem(Problem)
    /// A non-2xx answer without a usable problem body.
    case unexpectedStatus(Int)
    /// A 2xx answer that does not match the contract.
    case decoding(String)
    /// Anything else, for example an error thrown by a fake in a test.
    case unknown(String)

    /// Maps an arbitrary thrown error onto this type. `CancellationError` is not mapped: callers
    /// must handle cancellation before calling this.
    public init(_ error: any Error) {
        switch error {
        case let error as FleetError: self = error
        case let error as URLError: self = .transport(error.code)
        case let error as DecodingError: self = .decoding(Self.describe(error))
        default: self = .unknown(String(describing: error))
        }
    }

    /// A short sentence for the user. No stack traces, no URLs.
    public var message: String {
        switch self {
        case .invalidBaseURL:
            "The server address in Settings is not valid."
        case .invalidRequest:
            "The app built a request the server would not accept."
        case .transport(let code):
            Self.message(for: code)
        case .problem(let problem):
            problem.detail ?? problem.title
        case .unexpectedStatus(let status):
            "The server answered with HTTP \(status)."
        case .decoding:
            "The server's answer was not in the expected format."
        case .unknown:
            "Something went wrong."
        }
    }

    /// A hint about what to do next, when there is one.
    public var recovery: String? {
        switch self {
        case .invalidBaseURL:
            "Open Settings and enter an address such as http://localhost:8080."
        case .transport(let code) where Self.isReachabilityProblem(code):
            "Check that the server is running and that the address in Settings is right."
        case .transport(.notConnectedToInternet):
            "Check your connection."
        case .transport(.appTransportSecurityRequiresSecureConnection):
            "Use https, or localhost for plain http."
        case .problem(let problem) where problem.status >= 500:
            "Try again in a moment."
        case .unexpectedStatus(let status) where status >= 500:
            "Try again in a moment."
        default:
            nil
        }
    }

    private static func isReachabilityProblem(_ code: URLError.Code) -> Bool {
        switch code {
        case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .networkConnectionLost, .timedOut:
            true
        default:
            false
        }
    }

    private static func message(for code: URLError.Code) -> String {
        switch code {
        case .notConnectedToInternet: "You appear to be offline."
        case .timedOut: "The server took too long to answer."
        case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed: "Cannot reach the server."
        case .networkConnectionLost: "The connection to the server was lost."
        case .appTransportSecurityRequiresSecureConnection: "iOS blocked an insecure (http) connection to this host."
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected:
            "The secure connection to the server failed."
        default: "The request failed (network error \(code.rawValue))."
        }
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .keyNotFound(let key, let context):
            "missing key '\(key.stringValue)' at \(path(context))"
        case .typeMismatch(let type, let context):
            "type mismatch for \(type) at \(path(context)): \(context.debugDescription)"
        case .valueNotFound(let type, let context):
            "null where \(type) was expected at \(path(context))"
        case .dataCorrupted(let context):
            "corrupted data at \(path(context)): \(context.debugDescription)"
        @unknown default:
            "unknown decoding error"
        }
    }

    private static func path(_ context: DecodingError.Context) -> String {
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        return path.isEmpty ? "root" : path
    }
}
