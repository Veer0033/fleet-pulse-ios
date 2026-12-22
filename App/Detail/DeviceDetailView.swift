import SwiftUI
import FleetPulseKit

struct DeviceDetailView: View {
    @State private var model: DeviceDetailViewModel

    init(device: Device, environment: AppEnvironment) {
        _model = State(initialValue: DeviceDetailViewModel(
            device: device, repository: environment.repository, refreshInterval: environment.refreshInterval))
    }

    init(model: DeviceDetailViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        let formatters = Formatters()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(formatters: formatters)
                CurrentValuesCard(device: model.device, formatters: formatters)
                TemperatureCard(model: model, formatters: formatters)
                InsightCard(model: model, formatters: formatters)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(.background)
        .navigationTitle(model.device.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.load() }
        // Loads everything, then refreshes every 30 s while the screen is visible.
        .task { await model.run() }
        .accessibilityIdentifier("device-detail")
    }

    private func header(formatters: Formatters) -> some View {
        let device = model.device
        let now = Date.now
        return VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(device.location).font(.title3).foregroundStyle(.secondary)
                    Spacer()
                    StatusChip(StatusPresentation(device.status))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(device.location).font(.title3).foregroundStyle(.secondary)
                    StatusChip(StatusPresentation(device.status))
                }
            }
            Text("Last reading \(formatters.relative(device.lastSeenAt, to: now)), \(formatters.dayAndTime(device.lastSeenAt, now: now))")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("last-seen")
            if model.deviceRefreshError != nil {
                InlineErrorView(message: "Couldn't update these values.", retry: { Task { await model.load() } })
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - Current values

private struct CurrentValuesCard: View {
    let device: Device
    let formatters: Formatters

    /// Scales with Dynamic Type, so at accessibility sizes the tiles drop to one column instead of
    /// hyphenating "Temperature".
    @ScaledMetric(relativeTo: .body) private var tileMinimumWidth = 140

    var body: some View {
        Card(title: "Current values", systemImage: "gauge.with.dots.needle.33percent") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: tileMinimumWidth), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 12) {
                tile("Temperature", device.latest.map { formatters.temperature($0.temperatureC) } ?? "No reading",
                     spoken: device.latest.map { formatters.temperatureSpoken($0.temperatureC) } ?? "No reading", id: "temperature")
                tile("Humidity", device.latest.map { formatters.humidity($0.humidityPct) } ?? "No reading", id: "humidity")
                tile("Battery", formatters.battery(device.batteryPct) + (BatteryLevel.isLow(device.batteryPct) ? " (low)" : ""),
                     spoken: "\(device.batteryPct) percent\(BatteryLevel.isLow(device.batteryPct) ? ", low" : "")", id: "battery")
                tile("Signal", "\(formatters.signal(device.rssiDbm)), \(SignalQuality(rssiDbm: device.rssiDbm).label.lowercased())", id: "signal")
            }
        }
    }

    private func tile(_ title: String, _ value: String, spoken: String? = nil, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spoken ?? value)
        .accessibilityIdentifier("current-\(id)")
    }
}

// MARK: - Chart card

private struct TemperatureCard: View {
    let model: DeviceDetailViewModel
    let formatters: Formatters

    var body: some View {
        Card(title: "Temperature, last 60 minutes", systemImage: "chart.xyaxis.line") {
            switch model.chart {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .accessibilityLabel("Loading temperature chart")
                    .accessibilityIdentifier("chart-loading")
            case .empty:
                ContentUnavailableView("No readings", systemImage: "chart.xyaxis.line",
                                       description: Text("The device has not reported in the last hour."))
                    .frame(minHeight: 200)
                    .accessibilityIdentifier("chart-empty")
            case .failed(let error):
                InlineErrorView(message: error.message, retry: { Task { await model.loadReadings() } })
                    .accessibilityIdentifier("chart-error")
            case .series(let series):
                TemperatureChartView(series: series, formatters: formatters)
            }
        }
    }
}

// MARK: - Insight card

private struct InsightCard: View {
    let model: DeviceDetailViewModel
    let formatters: Formatters

    var body: some View {
        switch model.insight.state {
        case .idle, .loading:
            Card(title: "Insight", systemImage: "sparkles") {
                // Placeholder text keeps the card the right size while the model is thinking.
                VStack(alignment: .leading, spacing: 8) {
                    Text("Summarising the last hour of readings for this device.")
                    Text("Recommended actions will appear here.")
                }
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
                ProgressView("Writing insight")
                    .accessibilityIdentifier("insight-loading")
            }
        case .failed(let error):
            Card(title: "Insight", systemImage: "sparkles") {
                InlineErrorView(message: error.message, retry: { Task { await model.loadInsight() } })
                    .accessibilityIdentifier("insight-error")
            }
        case .loaded(let insight):
            InsightContent(
                insight: insight, formatters: formatters, refreshFailed: model.insight.refreshError != nil,
                retry: { Task { await model.loadInsight() } })
        }
    }
}

private struct InsightContent: View {
    let insight: Insight
    let formatters: Formatters
    let refreshFailed: Bool
    let retry: () -> Void

    var body: some View {
        let badge = SourceBadge(insight.source)
        let now = Date.now
        Card(title: "Insight", systemImage: "sparkles") {
            SourceBadgeView(badge: badge)
        } content: {
            StatusChip(severity: SeverityPresentation(insight.severity))

            Text(insight.summary)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("insight-summary")

            if !insight.anomalies.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Anomalies").font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    ForEach(Array(insight.anomalies.enumerated()), id: \.offset) { _, anomaly in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: anomaly.kind.symbolName)
                                .foregroundStyle(Tone.caution.foreground)
                                .frame(width: 24)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(anomaly.kind.title).font(.subheadline.weight(.medium))
                                Text(anomaly.detail).font(.subheadline).foregroundStyle(.secondary)
                                if let at = anomaly.at {
                                    Text("Since \(formatters.dayAndTime(at, now: now))").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            if !insight.recommendedActions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Recommended actions").font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    ForEach(Array(insight.recommendedActions.enumerated()), id: \.offset) { index, action in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(index + 1).").monospacedDigit().foregroundStyle(.secondary)
                            Text(action).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            Text(footer(now: now))
                .font(.caption)
                .foregroundStyle(.secondary)

            if refreshFailed {
                InlineErrorView(message: "Couldn't refresh the insight.", retry: retry)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insight-card")
    }

    private func footer(now: Date) -> String {
        let generated = "Generated \(formatters.dayAndTime(insight.generatedAt, now: now))"
        switch insight.source {
        case .claude: return generated + (insight.model.map { " by \($0)" } ?? "") + "."
        case .rules: return generated + " by fixed rules. No AI model was used."
        }
    }
}

private struct SourceBadgeView: View {
    let badge: SourceBadge

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: badge.symbolName)
            Text(badge.label).lineLimit(1)
        }
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(Color.accentColor)
            .background(Color.accentColor.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.4), lineWidth: 1))
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(badge.spokenLabel)
            .accessibilityIdentifier("source-badge-\(badge.label)")
    }
}

#Preview("Detail, AI insight") {
    NavigationStack {
        let repository = FakeFleetRepository()
        DeviceDetailView(model: DeviceDetailViewModel(device: FakeFleetData.sample().devices[1], repository: repository))
    }
}

#Preview("Detail, rules insight, dark") {
    NavigationStack {
        let repository = FakeFleetRepository()
        DeviceDetailView(model: DeviceDetailViewModel(device: FakeFleetData.sample().devices[3], repository: repository))
    }
    .preferredColorScheme(.dark)
}
