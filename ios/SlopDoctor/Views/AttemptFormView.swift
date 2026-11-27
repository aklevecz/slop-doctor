import SwiftUI
import UIKit

/// Add or edit a fix attempt (src/lib/components/AttemptForm.svelte).
struct AttemptFormView: View {
    let record: SlopCase
    let existing: Attempt?
    let number: Int
    let onSaved: (CaseFile) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var attemptedOn: Date
    @State private var worked: Bool
    @State private var notes: String
    @State private var image: PreparedPhoto?
    @State private var processingImage = false
    @State private var loadingPhoto = false
    @State private var fieldErrors: [String: String] = [:]
    @State private var banner: String?
    @State private var saving = false
    @State private var showSignIn = false

    init(record: SlopCase, existing: Attempt?, number: Int, onSaved: @escaping (CaseFile) -> Void) {
        self.record = record
        self.existing = existing
        self.number = number
        self.onSaved = onSaved
        _attemptedOn = State(initialValue: existing.flatMap { Format.date(fromYMD: $0.attemptedOn) } ?? Date())
        // A new attempt starts as "Fixed", as on the web.
        _worked = State(initialValue: existing?.worked ?? true)
        _notes = State(initialValue: existing?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let banner {
                        ErrorText(message: banner)
                            .accessibilityIdentifier("attempt.error")
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        Rule()
                        Text(verbatim: "Attempt \(number)").sectionHeading().accessibilityAddTraits(.isHeader)

                        PhotoField(
                            label: "Result image",
                            existingURL: model.imageURL(existing?.imageURL),
                            preview: image?.preview,
                            processing: processingImage,
                            error: fieldErrors["image"],
                            loading: $loadingPhoto,
                            onPick: { data in
                                // Mark busy now, so Save stays off between the pick and the processing task.
                                processingImage = true
                                Task { await process(data) }
                            }
                        )

                        Toggle(isOn: $worked) {
                            Text("This fixed it").capsLabel()
                        }
                        .tint(Theme.green)
                        .accessibilityIdentifier("attempt.worked")

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Date").capsLabel().accessibilityHidden(true)
                            DatePicker("Date", selection: $attemptedOn, displayedComponents: .date)
                                .labelsHidden()
                                .accessibilityIdentifier("attempt.date")
                            if let message = fieldErrors["attempted_on"] {
                                ErrorText(message: message)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Notes").capsLabel().accessibilityHidden(true)
                            TextField("What you tried", text: $notes, axis: .vertical)
                                .lineLimit(4...12)
                                .inkField()
                                .accessibilityLabel("Notes")
                                .accessibilityIdentifier("attempt.notes")
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Rule()
                        Text("Original").sectionHeading().accessibilityAddTraits(.isHeader)
                        if let original = model.imageURL(record.beforeURL) {
                            RemoteImage(url: original, contentMode: .fit)
                                .frame(height: 200)
                                .inkBorder()
                        }
                        Button("Open Repare ↗") {
                            if let url = URL(string: "https://getrepare.com") { openURL(url) }
                        }
                        .buttonStyle(.inkGhost)
                    }

                    if let message = fieldErrors["form"] {
                        ErrorText(message: message)
                            .accessibilityIdentifier("attempt.formError")
                    }
                }
                .padding(Theme.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .foregroundStyle(Theme.ink)
            .navigationTitle(existing == nil ? "Add attempt" : "Edit attempt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(saving)
                        .accessibilityIdentifier("attempt.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving…" : "Save") {
                        Task { await save() }
                    }
                    .bold()
                    .disabled(saving || processingImage || loadingPhoto)
                    .accessibilityIdentifier("attempt.save")
                }
            }
        }
        .interactiveDismissDisabled(saving)
        .sheet(isPresented: $showSignIn) {
            SignInView().environment(model)
        }
        .onChange(of: notes) { _, value in
            let clamped = FormValidation.clamp(value, to: FormValidation.maxText)
            if clamped != value { notes = clamped }
        }
    }

    private func process(_ original: Data) async {
        processingImage = true
        fieldErrors["image"] = nil
        let upload = await Task.detached(priority: .userInitiated) {
            PhotoProcessing.prepareForUpload(original)
        }.value
        processingImage = false
        guard let upload, let preview = UIImage(data: upload) else {
            fieldErrors["image"] = "That image couldn’t be read. Try another."
            return
        }
        image = PreparedPhoto(data: upload, preview: preview)
        fieldErrors["form"] = nil
    }

    private func save() async {
        banner = nil
        let ymd = Format.ymd(attemptedOn)
        // Editing without a new image keeps the saved one, so it still counts.
        let hasImage = image != nil || existing?.hasImage == true
        let errors = FormValidation.attemptErrors(attemptedOn: ymd, notes: notes, hasImage: hasImage)
        fieldErrors = errors
        guard errors.isEmpty else {
            banner = FormValidation.firstMessage(errors)
            return
        }

        let fields = AttemptFields(
            attemptedOn: ymd,
            worked: worked,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            image: image?.data.base64EncodedString()
        )
        let caseID = record.id

        saving = true
        defer { saving = false }
        do {
            let saved: CaseFile
            if let existing {
                let attemptID = existing.id
                saved = try await model.run { client in
                    try await client.updateAttempt(caseID: caseID, attemptID: attemptID, fields)
                }
            } else {
                saved = try await model.run { client in
                    try await client.addAttempt(caseID: caseID, fields)
                }
            }
            onSaved(saved)
            dismiss()
        } catch let error as APIError {
            guard !error.isCancellation else { return }
            fieldErrors = error.fieldErrors
            banner = error.message
            if error.isUnauthorized { showSignIn = true }
        } catch {
            banner = error.localizedDescription
        }
    }
}
