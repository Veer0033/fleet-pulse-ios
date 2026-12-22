import SwiftUI
import FleetPulseKit

/// A full-width error with a retry button, used for whole screens.
struct ErrorStateView: View {
    let title: String
    let error: FleetError
    let retry: () -> Void
    var openSettings: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
                .accessibilityIdentifier("error-state")  // on the label: an identifier on the container replaces the buttons' own
        } description: {
            Text([error.message, error.recovery].compactMap { $0 }.joined(separator: " "))
        } actions: {
            Button("Retry", action: retry)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("retry-button")
            if let openSettings {
                Button("Settings", action: openSettings)
                    .accessibilityIdentifier("error-settings-button")
            }
        }
    }
}

/// A compact error for one card on a screen that otherwise works.
struct InlineErrorView: View {
    let message: String
    let retry: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(Tone.caution.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Retry", action: retry)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("inline-retry-button")
        }
    }
}

/// A one-line notice that a refresh failed while older data is still shown.
struct StaleBanner: View {
    let error: FleetError
    let updatedAt: String?
    let retry: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Label {
                Text("Couldn't refresh. \(updatedAt.map { "Showing data from \($0)." } ?? "Showing older data.")")
                    .font(.footnote)
            } icon: {
                Image(systemName: "exclamationmark.arrow.triangle.2.circlepath")
            }
            .foregroundStyle(Tone.caution.foreground)
            Spacer(minLength: 0)
            Button("Retry", action: retry)
                .font(.footnote.weight(.semibold))
                .buttonStyle(.borderless)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stale-banner")
    }
}

extension DynamicTypeSize {
    var isAccessibilitySize: Bool { self >= .accessibility1 }
}
