import Foundation
import FleetPulseKit

/// Behaviour switches read from launch arguments, so UI tests and screenshots can run the real app
/// without a server. A normal launch (no arguments) uses the network and the saved base URL.
///
///     -fakeData <scenario>          use FakeFleetRepository instead of the network
///     -resetSettings                forget the saved base URL before the UI appears
///     -refreshIntervalSeconds <n>   auto-refresh period (default 30)
struct LaunchConfiguration: Equatable {
    enum Scenario: String, CaseIterable {
        /// Four devices matching the contract fixtures.
        case sample
        case empty
        /// The first device-list request fails, the retry succeeds.
        case failFirstLoad
        /// The insight takes three seconds, the chart is immediate.
        case slowInsight
        /// The first device-list request succeeds, the second fails, later ones succeed: the stale-data
        /// banner appears over a list that stays on screen.
        case refreshFails
    }

    var scenario: Scenario?
    var resetSettings = false
    var refreshInterval: Duration = DevicesViewModel.defaultRefreshInterval

    var usesFakeData: Bool { scenario != nil }

    init(arguments: [String] = []) {
        var index = arguments.startIndex
        while index < arguments.endIndex {
            switch arguments[index] {
            case "-fakeData":
                let next = arguments.index(after: index)
                let value = next < arguments.endIndex ? arguments[next] : nil
                scenario = value.flatMap(Scenario.init(rawValue:)) ?? .sample
            case "-resetSettings":
                resetSettings = true
            case "-refreshIntervalSeconds":
                let next = arguments.index(after: index)
                if next < arguments.endIndex, let seconds = Int(arguments[next]), seconds > 0 {
                    refreshInterval = .seconds(seconds)
                }
            default:
                break
            }
            index = arguments.index(after: index)
        }
    }
}
