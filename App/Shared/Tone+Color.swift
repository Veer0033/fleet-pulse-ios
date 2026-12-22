import SwiftUI
import UIKit
import FleetPulseKit

extension Tone {
    /// Text and icon colour. Chosen to reach 4.5:1 against `background` in light and dark mode
    /// (checked in `ToneContrastTests`); the system colours do not in light mode.
    var foreground: Color {
        switch self {
        case .good: Color(light: 0x17702F, dark: 0x6FD68F)
        case .caution: Color(light: 0x8A5200, dark: 0xFFB84D)
        case .critical: Color(light: 0xB3261E, dark: 0xFF8A80)
        case .neutral: Color(light: 0x4A5563, dark: 0xB4BCC8)
        }
    }

    var background: Color { foreground.opacity(0.14) }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1)
    }
}
