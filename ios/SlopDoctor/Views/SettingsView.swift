import SwiftUI

/// Which Slop Doctor server the app talks to.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var address = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Server")
                        .pageHeading()
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 12)

                    Text("Address").capsLabel().accessibilityHidden(true)
                    TextField(APIClient.defaultBaseURL.absoluteString, text: $address)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { save() }
                        .inkField()
                        .accessibilityLabel("Server address")
                        .accessibilityIdentifier("settings.server")

                    if let error {
                        ErrorText(message: error)
                            .accessibilityIdentifier("settings.error")
                    }

                    Text("Use https. Plain http works only for localhost or a local network address. Each server keeps its own sign-in.")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)

                    HStack(spacing: 8) {
                        Button("Save") { save() }
                            .buttonStyle(.ink)
                            .accessibilityIdentifier("settings.save")
                        Button("Use default") {
                            address = APIClient.defaultBaseURL.absoluteString
                            save()
                        }
                        .buttonStyle(.inkGhost)
                        .disabled(model.isDefaultServer)
                        .accessibilityIdentifier("settings.default")
                    }
                    .padding(.top, 12)
                }
                .padding(Theme.gutter)
            }
            .background(Theme.background)
            .foregroundStyle(Theme.ink)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear { address = model.serverURL.absoluteString }
        }
    }

    private func save() {
        switch ServerAddress.validate(address) {
        case .valid(let url):
            error = nil
            model.setServer(url)
            dismiss()
        case .invalid(let message):
            error = message
        }
    }
}
