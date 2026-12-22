import SwiftUI
import FleetPulseKit

struct RootView: View {
    let configuration: LaunchConfiguration

    @AppStorage(AppSettings.baseURLKey) private var baseURLString = BaseURL.defaultString
    @State private var showsSettings = false

    var body: some View {
        FleetNavigation(
            environment: .make(configuration: configuration, baseURLString: baseURLString),
            openSettings: { showsSettings = true }
        )
        // A new server may have different devices, so a base URL change starts the screens over.
        // The settings sheet is presented from here, outside this identity, so it stays open.
        .id(baseURLString)
        .sheet(isPresented: $showsSettings) {
            SettingsView()
        }
    }
}

/// The navigation stack and the two view models that must live as long as one base URL does.
private struct FleetNavigation: View {
    let environment: AppEnvironment
    let openSettings: () -> Void

    @State private var devices: DevicesViewModel

    init(environment: AppEnvironment, openSettings: @escaping () -> Void) {
        self.environment = environment
        self.openSettings = openSettings
        _devices = State(initialValue: DevicesViewModel(
            repository: environment.repository, refreshInterval: environment.refreshInterval))
    }

    var body: some View {
        NavigationStack {
            DevicesView(model: devices, openSettings: openSettings)
                .navigationDestination(for: Device.self) { device in
                    DeviceDetailView(device: device, environment: environment)
                }
        }
    }
}
