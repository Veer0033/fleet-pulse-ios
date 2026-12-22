import Testing
import UIKit
import Accessibility
import FleetPulseKit
@testable import FleetPulse

@Suite("Chart accessibility")
struct ChartAccessibilityTests {
    private let formatters = Formatters(locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!, calendar: Calendar(identifier: .gregorian))

    private func series() -> TemperatureSeries {
        let now = Date(timeIntervalSince1970: 1_797_933_600)
        return TemperatureSeries(readings: stride(from: 0, through: 55, by: 5).map { minutes in
            Reading(at: now.addingTimeInterval(Double(minutes - 55) * 60), temperatureC: 5 + Double(minutes) / 12, humidityPct: 50, batteryPct: 80, rssiDbm: -60)
        })
    }

    @Test func descriptorCarriesTheDataAndASpokenSummary() {
        let series = series()
        let descriptor = TemperatureChartDescriptor(series: series, formatters: formatters).makeChartDescriptor()

        #expect(descriptor.title == "Temperature, last 60 minutes")
        #expect(descriptor.summary == series.summary(formatters: formatters))
        #expect(descriptor.series.count == 1)
        #expect(descriptor.series[0].dataPoints.count == series.readings.count)
        #expect(descriptor.series[0].isContinuous)
        #expect((descriptor.yAxis as? AXNumericDataAxisDescriptor)?.range == series.yDomain)
    }

    @Test func descriptorAxesSpeakTimesAndTemperatures() throws {
        let series = series()
        let descriptor = TemperatureChartDescriptor(series: series, formatters: formatters).makeChartDescriptor()
        let xAxis = try #require(descriptor.xAxis as? AXNumericDataAxisDescriptor)
        let yAxis = try #require(descriptor.yAxis as? AXNumericDataAxisDescriptor)
        let first = try #require(series.readings.first)

        #expect(xAxis.valueDescriptionProvider(first.at.timeIntervalSince1970).replacingOccurrences(of: "\u{202F}", with: " ") == "9:05 AM")
        #expect(yAxis.valueDescriptionProvider(8.9) == "8.9 degrees Celsius")
    }

    @Test func descriptorSurvivesASingleReading() {
        let one = TemperatureSeries(readings: [Reading(at: .now, temperatureC: 4, humidityPct: 50, batteryPct: 80, rssiDbm: -60)])
        let descriptor = TemperatureChartDescriptor(series: one, formatters: formatters).makeChartDescriptor()
        let xAxis = descriptor.xAxis as? AXNumericDataAxisDescriptor
        #expect(xAxis.map { $0.range.upperBound > $0.range.lowerBound } == true, "a zero-width axis range is invalid")
    }
}

@Suite("Colour contrast")
struct ToneContrastTests {
    /// WCAG 2 relative luminance of an sRGB colour.
    private func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    private func rgb(_ color: UIColor, style: UIUserInterfaceStyle) -> (Double, Double, Double) {
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var (r, g, b, a) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
    }

    /// Contrast of the tone's text colour on its own chip background, which is the tone at 14 percent
    /// over the page background (white in light mode, black in dark mode: the worst cases).
    private func contrast(_ tone: Tone, style: UIUserInterfaceStyle) -> Double {
        let (fr, fg, fb) = rgb(UIColor(tone.foreground), style: style)
        let page: Double = style == .dark ? 0 : 1
        let alpha = 0.14
        let (br, bg, bb) = (fr * alpha + page * (1 - alpha), fg * alpha + page * (1 - alpha), fb * alpha + page * (1 - alpha))
        let (lf, lb) = (luminance(fr, fg, fb), luminance(br, bg, bb))
        return (max(lf, lb) + 0.05) / (min(lf, lb) + 0.05)
    }

    @Test(arguments: [Tone.good, .caution, .critical, .neutral], [UIUserInterfaceStyle.light, .dark])
    func toneTextMeetsWCAGAA(tone: Tone, style: UIUserInterfaceStyle) {
        let ratio = contrast(tone, style: style)
        #expect(ratio >= 4.5, "\(tone) in \(style == .dark ? "dark" : "light") mode has contrast \(ratio)")
    }
}
