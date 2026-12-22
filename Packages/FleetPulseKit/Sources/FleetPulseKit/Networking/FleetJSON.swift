import Foundation

/// JSON coding rules for the Fleet Pulse contract.
///
/// The contract sends RFC 3339 timestamps without fractional seconds (`2026-12-22T10:00:00Z`). The
/// decoder also accepts fractional seconds and numeric offsets, because the contract's `date-time`
/// format allows them and a backend change should not break every client.
public enum FleetJSON {
    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = parseDate(text) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "Not an ISO 8601 date-time: \(text)")
            }
            return date
        }
        return decoder
    }

    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatDate(date))
        }
        return encoder
    }

    /// Parses `2026-12-22T10:00:00Z`, `...00.123Z` and `...00+05:30`. Returns `nil` for anything else,
    /// including a date-time without an offset.
    public static func parseDate(_ text: String) -> Date? {
        for style in parseStyles {
            if let date = try? Date(text, strategy: style) { return date }
        }
        return nil
    }

    /// Writes the contract's canonical form: UTC, no fractional seconds.
    public static func formatDate(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .gmt))
    }

    // `Date.ISO8601FormatStyle()` already accepts fractional seconds and offsets on current OS
    // versions. The explicit fallbacks keep this working if that leniency ever changes.
    private static let parseStyles: [Date.ISO8601FormatStyle] = [
        Date.ISO8601FormatStyle(),
        Date.ISO8601FormatStyle(includingFractionalSeconds: true),
        Date.ISO8601FormatStyle(timeZoneSeparator: .colon),
        Date.ISO8601FormatStyle(timeZoneSeparator: .colon, includingFractionalSeconds: true),
    ]
}
