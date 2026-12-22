import SwiftUI
import FleetPulseKit

struct SettingsView: View {
    @AppStorage(AppSettings.baseURLKey) private var storedBaseURL = BaseURL.defaultString
    @State private var draft = ""
    @State private var didReset = false
    @Environment(\.dismiss) private var dismiss

    private var validation: Result<URL, BaseURL.ValidationError> { BaseURL.validate(draft) }

    private var normalisedDraft: String? {
        if case .success(let url) = validation { url.absoluteString } else { nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Server address", text: $draft)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(save)
                        .accessibilityIdentifier("base-url-field")
                } header: {
                    Text("Server")
                } footer: {
                    footer
                }

                Section {
                    Button("Reset to default", role: .destructive, action: reset)
                        .disabled(storedBaseURL == BaseURL.defaultString && draft == BaseURL.defaultString)
                        .accessibilityIdentifier("reset-base-url")
                } footer: {
                    Text("The default is \(BaseURL.defaultString).")
                }

                Section("About") {
                    LabeledContent("API contract", value: AppSettings.contractVersion)
                    LabeledContent("Data", value: "Simulated sensors only")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("cancel-settings")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(normalisedDraft == nil)
                        .accessibilityIdentifier("save-base-url")
                }
            }
        }
        .onAppear { draft = storedBaseURL }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("settings")
    }

    @ViewBuilder
    private var footer: some View {
        if case .failure(let error) = validation {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill").accessibilityHidden(true)
                Text(error.message).accessibilityIdentifier("base-url-error")
            }
            .foregroundStyle(Tone.critical.foreground)
        } else if didReset {
            Text("Reset to the default address.")
                .accessibilityIdentifier("base-url-reset-note")
        } else {
            Text("Plain http works only for localhost. Use https for any other server. On a physical device, localhost is the device itself.")
        }
    }

    private func save() {
        guard let value = normalisedDraft else { return }
        storedBaseURL = value
        dismiss()
    }

    private func reset() {
        storedBaseURL = BaseURL.defaultString
        draft = BaseURL.defaultString
        didReset = true
    }
}

#Preview("Settings") {
    SettingsView()
}
