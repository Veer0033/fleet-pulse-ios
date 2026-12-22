import Foundation

/// The server address the user can type in Settings.
public enum BaseURL {
    public static let defaultString = "http://localhost:8080"

    /// Hosts the app accepts for plain http: the loopback interface under its three spellings. Anything
    /// else must be https. iOS itself would allow more (see `docs/adr/0003-app-transport-security.md`),
    /// so this list, not ATS, is what keeps cleartext traffic to the local machine.
    public static let cleartextHosts: Set<String> = ["localhost", "127.0.0.1", "[::1]"]

    public enum ValidationError: Error, Equatable, Sendable {
        case empty
        case notAURL
        case unsupportedScheme
        case missingHost
        case hasCredentials
        case hasQueryOrFragment
        case cleartextNotAllowed(host: String)

        public var message: String {
            switch self {
            case .empty: "Enter a server address."
            case .notAURL: "That is not a valid address."
            case .unsupportedScheme: "Start the address with http:// or https://."
            case .missingHost: "The address needs a host name."
            case .hasCredentials: "Do not put a user name or password in the address."
            case .hasQueryOrFragment: "Leave out everything after the path (no ? or #)."
            case .cleartextNotAllowed(let host):
                "Plain http is only accepted for localhost. Use https for \(host)."
            }
        }
    }

    /// Normalises (trims whitespace and a trailing slash) and checks a typed address.
    public static func validate(_ input: String) -> Result<URL, ValidationError> {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .failure(.empty) }
        guard var components = URLComponents(string: text) else { return .failure(.notAURL) }

        guard let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return .failure(.unsupportedScheme)
        }
        guard let host = components.host?.lowercased(), !host.isEmpty else { return .failure(.missingHost) }
        guard components.user == nil, components.password == nil else { return .failure(.hasCredentials) }
        guard components.query == nil, components.fragment == nil else { return .failure(.hasQueryOrFragment) }
        if scheme == "http", !cleartextHosts.contains(host) {
            return .failure(.cleartextNotAllowed(host: host))
        }

        components.scheme = scheme
        components.host = host
        while components.path.hasSuffix("/") { components.path.removeLast() }
        guard let url = components.url else { return .failure(.notAURL) }
        return .success(url)
    }
}
