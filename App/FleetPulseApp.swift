import SwiftUI
import FleetPulseKit

@main
struct FleetPulseApp: App {
    private let configuration = LaunchConfiguration(arguments: ProcessInfo.processInfo.arguments)

    init() {
        if configuration.resetSettings {
            UserDefaults.standard.removeObject(forKey: AppSettings.baseURLKey)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(configuration: configuration)
        }
    }
}
