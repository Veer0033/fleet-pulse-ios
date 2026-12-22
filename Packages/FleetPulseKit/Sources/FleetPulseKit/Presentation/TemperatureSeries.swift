import Foundation

/// The last hour of temperature readings plus the numbers a chart and its accessibility summary need.
public struct TemperatureSeries: Sendable, Equatable {
    public static let window: Duration = .seconds(60 * 60)
    public static let windowMinutes = 60

    /// Oldest first.
    public let readings: [Reading]
    public let safeRange: ClosedRange<Double>

    public init(readings: [Reading], safeRange: ClosedRange<Double> = Thresholds.safeTemperatureRange) {
        self.readings = readings.sorted { $0.at < $1.at }
        self.safeRange = safeRange
    }

    public var isEmpty: Bool { readings.isEmpty }
    public var latest: Reading? { readings.last }
    public var lowest: Reading? { readings.min { $0.temperatureC < $1.temperatureC } }
    public var highest: Reading? { readings.max { $0.temperatureC < $1.temperatureC } }

    public var timeSpan: ClosedRange<Date>? {
        guard let first = readings.first?.at, let last = readings.last?.at else { return nil }
        return first...last
    }

    /// X axis tick times: every quarter hour on the clock (`:00`, `:15`, `:30`, `:45`) inside the span, so
    /// the labels read as round times. Falls back to the two end points for a span shorter than that.
    /// Quarter hours are the same instants in every time zone, including the +05:30 and +05:45 ones.
    public var axisTicks: [Date] {
        guard let span = timeSpan else { return [] }
        let step = 15.0 * 60
        let first = (span.lowerBound.timeIntervalSince1970 / step).rounded(.up) * step
        let ticks = stride(from: first, through: span.upperBound.timeIntervalSince1970, by: step).map(Date.init(timeIntervalSince1970:))
        return ticks.isEmpty ? [span.lowerBound, span.upperBound] : ticks
    }

    /// Y axis bounds: the safe band plus the data, with one degree of padding, so the band is always
    /// visible even when the readings are far from it.
    public var yDomain: ClosedRange<Double> {
        let low = min(safeRange.lowerBound, lowest?.temperatureC ?? safeRange.lowerBound)
        let high = max(safeRange.upperBound, highest?.temperatureC ?? safeRange.upperBound)
        return (low - 1).rounded(.down)...(high + 1).rounded(.up)
    }

    public func isOutOfRange(_ reading: Reading) -> Bool { !safeRange.contains(reading.temperatureC) }

    /// Where the current unbroken stretch outside the band started, or `nil` if the newest reading is
    /// inside it (or there are no readings).
    public var currentExcursionStart: Date? {
        guard let latest, isOutOfRange(latest) else { return nil }
        var start = latest.at
        for reading in readings.reversed() {
            guard isOutOfRange(reading) else { break }
            start = reading.at
        }
        return start
    }

    /// Text for VoiceOver and for the caption under the chart.
    public func summary(formatters: Formatters) -> String {
        guard let latest, let lowest, let highest, let timeSpan else {
            return "No temperature readings in the last hour."
        }
        let band = "\(Int(safeRange.lowerBound)) to \(Int(safeRange.upperBound)) degrees Celsius"
        var sentences = [
            "Temperature over the last hour, \(readings.count) readings from \(formatters.time(timeSpan.lowerBound)) to \(formatters.time(timeSpan.upperBound)).",
            "Lowest \(formatters.temperatureSpoken(lowest.temperatureC)), highest \(formatters.temperatureSpoken(highest.temperatureC)).",
        ]
        if let start = currentExcursionStart {
            let direction = latest.temperatureC > safeRange.upperBound ? "above" : "below"
            sentences.append("Latest \(formatters.temperatureSpoken(latest.temperatureC)), \(direction) the safe range of \(band) since \(formatters.time(start)).")
        } else {
            sentences.append("Latest \(formatters.temperatureSpoken(latest.temperatureC)), inside the safe range of \(band).")
        }
        return sentences.joined(separator: " ")
    }
}
