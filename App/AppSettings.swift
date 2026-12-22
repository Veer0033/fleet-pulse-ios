import Foundation
import FleetPulseKit

enum AppSettings {
    /// `UserDefaults` key behind `@AppStorage`. The Settings screen writes it, the root view reads it.
    static let baseURLKey = "baseURL"
    static let contractVersion = "1.0.0"
}
