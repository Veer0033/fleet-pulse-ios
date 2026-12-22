import Foundation

/// RFC 9457 problem details, as returned by the API with `application/problem+json`.
public struct Problem: Codable, Sendable, Equatable {
    public let type: String
    public let title: String
    public let status: Int
    public let detail: String?
    public let instance: String?

    public init(type: String, title: String, status: Int, detail: String? = nil, instance: String? = nil) {
        self.type = type
        self.title = title
        self.status = status
        self.detail = detail
        self.instance = instance
    }
}
