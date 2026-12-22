import SwiftUI
import FleetPulseKit

struct DevicesView: View {
    let model: DevicesViewModel
    let openSettings: () -> Void

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            .navigationTitle("Devices")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape", action: openSettings)
                        .accessibilityIdentifier("settings-button")
                }
            }
            // Runs the first load and then the 30 s refresh loop. It is cancelled when this screen is
            // covered by Detail, leaves the window, or the app stops being active, and restarts (with an
            // immediate reload) when it comes back.
            .task(id: scenePhase == .active) {
                guard scenePhase == .active else { return }
                await model.run()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.content {
        case .loading:
            ProgressView("Loading devices")
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("loading-indicator")
        case .empty:
            ContentUnavailableView {
                Label("No devices", systemImage: "sensor")
                    .accessibilityIdentifier("empty-state")
            } description: {
                Text("The server returned an empty fleet. Devices appear here once they report.")
            } actions: {
                Button("Refresh") { Task { await model.load() } }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("retry-button")
            }
        case .failed(let error):
            ErrorStateView(
                title: "Can't load devices", error: error,
                retry: { Task { await model.load() } }, openSettings: openSettings)
        case .devices(let devices):
            list(devices)
        }
    }

    private func list(_ devices: [Device]) -> some View {
        let formatters = Formatters()
        let now = Date.now
        return List {
            if let error = model.devices.refreshError {
                Section {
                    StaleBanner(
                        error: error,
                        updatedAt: model.devices.lastUpdated.map(formatters.time),
                        retry: { Task { await model.load() } })
                }
            }
            Section {
                ForEach(devices) { device in
                    NavigationLink(value: device) {
                        DeviceRowView(row: DeviceRowPresentation(device, formatters: formatters, now: now))
                    }
                }
            } header: {
                if let summary = model.summary {
                    Text(summary.text)
                        .textCase(nil)
                        .accessibilityIdentifier("fleet-summary")
                }
            } footer: {
                if let updated = model.devices.lastUpdated {
                    Text("Updated \(formatters.time(updated)). Refreshes every \(model.refreshInterval.components.seconds) seconds.")
                }
            }
        }
        .accessibilityIdentifier("devices-list")
        .refreshable { await model.load() }
    }
}

#Preview("Devices") {
    NavigationStack {
        DevicesView(model: DevicesViewModel(repository: FakeFleetRepository()), openSettings: {})
    }
}

#Preview("Devices, large text, dark") {
    NavigationStack {
        DevicesView(model: DevicesViewModel(repository: FakeFleetRepository()), openSettings: {})
    }
    .dynamicTypeSize(.accessibility2)
    .preferredColorScheme(.dark)
}
