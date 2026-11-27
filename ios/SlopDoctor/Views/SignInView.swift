import SwiftUI

/// The owner's sign-in (src/routes/login/+page.svelte). The key is exchanged for a token
/// and never stored.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var key = ""
    @State private var error: String?
    @State private var busy = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Sign in")
                        .pageHeading()
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 12)

                    Text("Admin key").capsLabel().accessibilityHidden(true)
                    SecureField("", text: $key)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($focused)
                        .onSubmit { Task { await submit() } }
                        .inkField()
                        .accessibilityLabel("Admin key")
                        .accessibilityIdentifier("signIn.key")

                    if let error {
                        ErrorText(message: error)
                            .accessibilityIdentifier("signIn.error")
                    }

                    Button(busy ? "Signing in…" : "Sign in") {
                        Task { await submit() }
                    }
                    .buttonStyle(.ink)
                    .disabled(busy || key.isEmpty)
                    .padding(.top, 10)
                    .accessibilityIdentifier("signIn.submit")

                    Text(verbatim: "Server: \(model.serverURL.host() ?? model.serverURL.absoluteString)")
                        .capsLabel()
                        .opacity(0.7)
                        .padding(.top, 20)
                }
                .padding(Theme.gutter)
                .frame(maxWidth: 400, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.background)
            .foregroundStyle(Theme.ink)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("signIn.cancel")
                }
            }
            .onAppear { focused = true }
        }
    }

    private func submit() async {
        // An empty key would only count as a wrong try against the lockout.
        guard !busy, !key.isEmpty else { return }
        busy = true
        defer { busy = false }
        do {
            try await model.signIn(key: key)
            key = ""
            dismiss()
        } catch let failure as APIError {
            guard !failure.isCancellation else { return }
            error = failure.message
            key = ""
        } catch {
            self.error = error.localizedDescription
            key = ""
        }
    }
}
