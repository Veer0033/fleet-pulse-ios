import SwiftUI
import FleetPulseKit

/// A status pill: icon, text and colour together, so it never relies on colour alone.
struct StatusChip: View {
    let label: String
    let symbolName: String
    let tone: Tone
    var spokenLabel: String?

    init(_ status: StatusPresentation) {
        label = status.label
        symbolName = status.symbolName
        tone = status.tone
        spokenLabel = "Status \(status.spokenLabel)"
    }

    init(severity: SeverityPresentation) {
        label = severity.label
        symbolName = severity.symbolName
        tone = severity.tone
        spokenLabel = "Severity \(severity.label)"
    }

    var body: some View {
        // An explicit HStack rather than Label: inside a List row the Label collapsed to its icon only
        // and the capsule grew tall (see docs/findings.md).
        HStack(spacing: 4) {
            Image(systemName: symbolName)
            Text(label).lineLimit(1)
        }
            .font(.caption.weight(.bold))
            .foregroundStyle(tone.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tone.background, in: Capsule())
            .overlay(Capsule().strokeBorder(tone.foreground.opacity(0.35), lineWidth: 1))
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel ?? label)
            .accessibilityIdentifier("status-chip-\(label)")
    }
}

#Preview("Chips") {
    VStack(alignment: .leading, spacing: 12) {
        ForEach(DeviceStatus.allCases, id: \.self) { StatusChip(StatusPresentation($0)) }
        ForEach(InsightSeverity.allCases, id: \.self) { StatusChip(severity: SeverityPresentation($0)) }
    }
    .padding()
}
