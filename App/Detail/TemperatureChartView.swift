import SwiftUI
import Charts
import Accessibility
import FleetPulseKit

/// Temperature over the last hour with the 2 to 8 degrees C band shaded.
struct TemperatureChartView: View {
    let series: TemperatureSeries
    let formatters: Formatters

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            chart
                .frame(height: 220)
                // Swift Charts exposes one VoiceOver element per mark, labelled with bin ranges such as
                // "9:22 PM to 9:27 PM", including the shaded band (see docs/findings.md). Collapse them
                // into one element that reads the summary; the descriptor adds the audio graph.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Temperature chart, last 60 minutes")
                .accessibilityValue(series.summary(formatters: formatters))
                .accessibilityChartDescriptor(TemperatureChartDescriptor(series: series, formatters: formatters))
                .accessibilityIdentifier("temperature-chart")
            caption
        }
    }

    private var chart: some View {
        let band = series.safeRange
        let bandColor = Tone.good.foreground
        return Chart {
            if let span = series.timeSpan {
                // The safe band: an area between two constant y values, spanning the plotted time.
                ForEach([span.lowerBound, span.upperBound], id: \.self) { time in
                    AreaMark(
                        x: .value("Time", time),
                        yStart: .value("Safe minimum", band.lowerBound),
                        yEnd: .value("Safe maximum", band.upperBound),
                        series: .value("Series", "Safe range")
                    )
                    .foregroundStyle(bandColor.opacity(0.16))
                }
            }
            RuleMark(y: .value("Safe maximum", band.upperBound))
                .foregroundStyle(bandColor.opacity(0.8))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .annotation(position: .top, alignment: .leading, spacing: 2) {
                    Text("\(Int(band.upperBound)) °C").font(.caption2).foregroundStyle(bandColor)
                }
            RuleMark(y: .value("Safe minimum", band.lowerBound))
                .foregroundStyle(bandColor.opacity(0.8))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .annotation(position: .bottom, alignment: .leading, spacing: 2) {
                    Text("\(Int(band.lowerBound)) °C").font(.caption2).foregroundStyle(bandColor)
                }

            ForEach(series.readings) { reading in
                LineMark(
                    x: .value("Time", reading.at),
                    y: .value("Temperature", reading.temperatureC),
                    series: .value("Series", "Temperature")
                )
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .foregroundStyle(Color.accentColor)
            }
            // Readings outside the band get a different marker shape, not only a different colour.
            ForEach(series.readings.filter(series.isOutOfRange)) { reading in
                PointMark(x: .value("Time", reading.at), y: .value("Temperature", reading.temperatureC))
                    .symbol(.diamond)
                    .symbolSize(60)
                    .foregroundStyle(Tone.caution.foreground)
            }
            if let latest = series.latest {
                PointMark(x: .value("Time", latest.at), y: .value("Temperature", latest.temperatureC))
                    .symbolSize(90)
                    .foregroundStyle(series.isOutOfRange(latest) ? Tone.caution.foreground : Color.accentColor)
                    .annotation(position: .top, spacing: 4) {
                        Text(formatters.temperature(latest.temperatureC))
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                    }
            }
        }
        .chartYScale(domain: series.yDomain)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let degrees = value.as(Double.self) { Text("\(Int(degrees))") }
                }
            }
        }
        .chartYAxisLabel("°C", position: .topLeading)
        .chartXAxis {
            AxisMarks(values: series.axisTicks) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(collisionResolution: .greedy) {
                    if let date = value.as(Date.self) { Text(formatters.time(date)) }
                }
            }
        }
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let lowest = series.lowest, let highest = series.highest {
                Text("Low \(formatters.temperature(lowest.temperatureC)), high \(formatters.temperature(highest.temperatureC))")
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
            }
            if let start = series.currentExcursionStart, let latest = series.latest {
                Label(
                    "\(latest.temperatureC > series.safeRange.upperBound ? "Above" : "Below") the safe range since \(formatters.time(start))",
                    systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Tone.caution.foreground)
            }
            Text("Shaded band: safe range, \(Int(series.safeRange.lowerBound)) to \(Int(series.safeRange.upperBound)) °C. Diamonds mark readings outside it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)  // The chart's own descriptor carries the same facts for VoiceOver.
    }
}

/// Gives VoiceOver users the data as an audio graph plus a spoken summary.
struct TemperatureChartDescriptor: AXChartDescriptorRepresentable {
    let series: TemperatureSeries
    let formatters: Formatters

    func makeChartDescriptor() -> AXChartDescriptor {
        let times = series.readings.map { $0.at.timeIntervalSince1970 }
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Time",
            range: (times.min() ?? 0)...max(times.max() ?? 1, (times.min() ?? 0) + 1),
            gridlinePositions: [],
            valueDescriptionProvider: { formatters.time(Date(timeIntervalSince1970: $0)) })
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Temperature in degrees Celsius",
            range: series.yDomain,
            gridlinePositions: [],
            valueDescriptionProvider: { formatters.temperatureSpoken($0) })
        let points = series.readings.map { AXDataPoint(x: $0.at.timeIntervalSince1970, y: $0.temperatureC) }
        let dataSeries = AXDataSeriesDescriptor(name: "Temperature", isContinuous: true, dataPoints: points)
        return AXChartDescriptor(
            title: "Temperature, last 60 minutes",
            summary: series.summary(formatters: formatters),
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [dataSeries])
    }
}
