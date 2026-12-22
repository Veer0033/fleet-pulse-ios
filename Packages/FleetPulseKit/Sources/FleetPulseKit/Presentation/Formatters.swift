import Foundation

/// Locale- and time-zone-aware text for values. Everything that touches the clock or the locale takes
/// them as parameters so tests are deterministic. The app passes `.current` for both, which is what
/// makes times show in the phone's local time zone.
public struct Formatters: Sendable {
    public var locale: Locale
    public var timeZone: TimeZone
    public var calendar: Calendar

    public init(locale: Locale = .current, timeZone: TimeZone = .current, calendar: Calendar = .current) {
        self.locale = locale
        var calendar = calendar
        calendar.timeZone = timeZone
        calendar.locale = locale
        self.timeZone = timeZone
        self.calendar = calendar
    }

    // MARK: Numbers

    /// `4.1 °C`. The unit is always Celsius: the contract and the 2 to 8 band are in Celsius.
    public func temperature(_ celsius: Double) -> String {
        "\(number(celsius, fractionDigits: 1)) °C"
    }

    /// `4.1 degrees Celsius`, for VoiceOver.
    public func temperatureSpoken(_ celsius: Double) -> String {
        let value = Measurement(value: celsius, unit: UnitTemperature.celsius)
        return value.formatted(
            .measurement(width: .wide, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))).locale(locale))
    }

    public func humidity(_ percent: Double) -> String {
        "\(number(percent, fractionDigits: 0)) %"
    }

    public func battery(_ percent: Int) -> String {
        "\(number(Double(percent), fractionDigits: 0)) %"
    }

    public func signal(_ rssiDbm: Int) -> String {
        "\(number(Double(rssiDbm), fractionDigits: 0)) dBm"
    }

    private func number(_ value: Double, fractionDigits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)).locale(locale))
    }

    // MARK: Times

    /// `10:00 AM` or `10:00`, in `timeZone`. In English the space before AM/PM is U+202F, a narrow
    /// no-break space, not a plain space.
    public func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: timeZone))
    }

    /// `10:00 AM` for today, `Dec 21 at 10:00 AM` otherwise (English; the connector word is localised).
    public func dayAndTime(_ date: Date, now: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return time(date) }
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
            .month(.abbreviated).day().hour().minute()
        return date.formatted(style)
    }

    /// `38m ago`, or `now` for anything under 45 seconds. Relative to the injected `now`.
    public func relative(_ date: Date, to now: Date) -> String {
        relative(date, to: now, style: .abbreviated)
    }

    /// `38 minutes ago`, for VoiceOver.
    public func relativeSpoken(_ date: Date, to now: Date) -> String {
        relative(date, to: now, style: .full)
    }

    private func relative(_ date: Date, to now: Date, style: RelativeDateTimeFormatter.UnitsStyle) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.unitsStyle = style
        formatter.dateTimeStyle = .named
        let reference = abs(now.timeIntervalSince(date)) < 45 ? now : date
        return formatter.localizedString(for: reference, relativeTo: now)
    }
}
