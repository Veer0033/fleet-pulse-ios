import SwiftUI
import FleetPulseKit

struct DeviceRowView: View {
    let row: DeviceRowPresentation

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            metrics
        }
        .padding(.vertical, 4)
        // One element per row for VoiceOver, with the full sentence from the view model.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityIdentifier("device-row-\(row.id)")
    }

    private var header: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).font(.headline)
                Text(row.location).font(.subheadline).foregroundStyle(.secondary)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            StatusChip(row.status)
        }
    }

    private var metrics: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 16) { metricViews }
            VStack(alignment: .leading, spacing: 6) { metricViews }
        }
    }

    @ViewBuilder
    private var metricViews: some View {
        let outOfRange = row.temperatureIsOutOfRange
        metric(
            row.temperature ?? "No reading",
            icon: Image(systemName: outOfRange ? "thermometer.high" : "thermometer.medium"),
            color: row.temperature == nil ? Color.secondary : (outOfRange ? Tone.caution.foreground : Color.primary),
            font: .title3.weight(.semibold))
        metric(
            row.batteryIsLow ? "\(row.battery) low" : row.battery,
            icon: Image(systemName: row.batterySymbol),
            color: row.batteryIsLow ? Tone.caution.foreground : Color.secondary,
            font: .subheadline)
        metric(
            row.signal,
            icon: Image(systemName: "cellularbars", variableValue: row.signalQuality.level),
            color: row.signalQuality == .weak ? Tone.caution.foreground : Color.secondary,
            font: .subheadline)
    }

    /// Icon and text side by side, never wrapping, so `ViewThatFits` can fall back to a vertical stack.
    /// (`Label` with `fixedSize` lost its title inside a List row, see docs/findings.md.)
    private func metric(_ text: String, icon: Image, color: Color, font: Font) -> some View {
        HStack(spacing: 6) {
            icon
            Text(text).monospacedDigit()
        }
        .font(font)
        .foregroundStyle(color)
        .fixedSize(horizontal: true, vertical: false)
    }
}
