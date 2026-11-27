import SwiftUI
import UIKit

/// New case and edit case (src/lib/components/CaseForm.svelte).
struct CaseFormView: View {
    enum Mode {
        case create
        case edit(SlopCase)
    }

    let mode: Mode
    let onSaved: (CaseFile) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var place: String
    @State private var kind: CaseKind
    @State private var spottedOn: Date
    @State private var diagnosis: String
    @State private var pin: Pin?
    @State private var pinFocus = 0
    @State private var photo: PreparedPhoto?
    @State private var processingPhoto = false
    @State private var loadingPhoto = false
    @State private var note: String?
    @State private var fieldErrors: [String: String] = [:]
    @State private var banner: String?
    @State private var saving = false
    @State private var locating = false
    @State private var showSignIn = false
    @State private var locator = LocationProvider()

    init(mode: Mode, onSaved: @escaping (CaseFile) -> Void) {
        self.mode = mode
        self.onSaved = onSaved
        switch mode {
        case .create:
            _title = State(initialValue: "")
            _place = State(initialValue: "")
            _kind = State(initialValue: .other)
            _spottedOn = State(initialValue: Date())
            _diagnosis = State(initialValue: "")
            _pin = State(initialValue: nil)
        case .edit(let record):
            _title = State(initialValue: record.title)
            _place = State(initialValue: record.place)
            _kind = State(initialValue: record.kind.editable)
            _spottedOn = State(initialValue: Format.date(fromYMD: record.spottedOn) ?? Date())
            _diagnosis = State(initialValue: record.diagnosis)
            _pin = State(initialValue: Pin(latitude: record.lat, longitude: record.lng))
        }
    }

    private var existing: SlopCase? {
        if case .edit(let record) = mode { return record }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let banner {
                        ErrorText(message: banner)
                            .accessibilityIdentifier("form.error")
                    }
                    slopSection
                    locationSection
                    if let message = fieldErrors["form"] {
                        ErrorText(message: message)
                    }
                }
                .padding(Theme.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .foregroundStyle(Theme.ink)
            .navigationTitle(existing.map { "Edit case \(Format.caseNo($0.id))" } ?? "New case")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(saving)
                        .accessibilityIdentifier("form.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving…" : "Save") {
                        Task { await save() }
                    }
                    .bold()
                    .disabled(saving || processingPhoto || loadingPhoto)
                    .accessibilityIdentifier("form.save")
                }
            }
        }
        .interactiveDismissDisabled(saving)
        .sheet(isPresented: $showSignIn) {
            SignInView().environment(model)
        }
        .onChange(of: title) { _, value in
            let clamped = FormValidation.clamp(value, to: FormValidation.maxTitle)
            if clamped != value { title = clamped }
        }
        .onChange(of: place) { _, value in
            let clamped = FormValidation.clamp(value, to: FormValidation.maxPlace)
            if clamped != value { place = clamped }
        }
        .onChange(of: diagnosis) { _, value in
            let clamped = FormValidation.clamp(value, to: FormValidation.maxText)
            if clamped != value { diagnosis = clamped }
        }
    }

    // MARK: Sections

    private var slopSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Rule()
            Text("Slop").sectionHeading().accessibilityAddTraits(.isHeader)

            PhotoField(
                label: "Photo",
                existingURL: model.imageURL(existing?.beforeURL),
                preview: photo?.preview,
                processing: processingPhoto,
                error: fieldErrors["before"],
                loading: $loadingPhoto,
                onPick: { data in
                    // Mark busy now, so Save stays off between the pick and the processing task.
                    processingPhoto = true
                    Task { await process(data) }
                }
            )

            field("Name", error: fieldErrors["title"]) {
                TextField("", text: $title)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.next)
                    .inkField()
                    .accessibilityLabel("Name")
                    .accessibilityIdentifier("form.title")
            }

            field("Kind", error: nil) {
                Picker("Kind", selection: $kind) {
                    ForEach(CaseKind.known, id: \.self) { option in
                        Text(verbatim: option.label).tag(option)
                    }
                }
                .pickerStyle(.menu)
                .tint(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .inkField()
                .accessibilityIdentifier("form.kind")
            }

            field("Spotted on", error: fieldErrors["spotted_on"]) {
                DatePicker("Spotted on", selection: $spottedOn, in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
                    .accessibilityIdentifier("form.spottedOn")
            }

            field("Diagnosis", error: nil) {
                TextField("What’s wrong with it", text: $diagnosis, axis: .vertical)
                    .lineLimit(4...12)
                    .inkField()
                    .accessibilityLabel("Diagnosis")
                    .accessibilityIdentifier("form.diagnosis")
            }
        }
    }

    private var locationSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Rule()
            HStack {
                Text("Location").sectionHeading().accessibilityAddTraits(.isHeader)
                Spacer()
                Button(locating ? "Locating…" : "Use my location") {
                    Task { await useMyLocation() }
                }
                .buttonStyle(.inkGhost)
                .disabled(locating)
                .accessibilityIdentifier("form.locate")
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: pin.map { Format.coordinates($0.latitude, $0.longitude) } ?? "Tap the map")
                    .capsLabel()
                    .accessibilityIdentifier("form.coordinates")
                PinPickerView(pin: $pin, focusRequest: pinFocus)
                    .frame(height: 320)
                if let note {
                    Text(verbatim: note).capsLabel()
                        .accessibilityIdentifier("form.note")
                }
                if let message = fieldErrors["location"] {
                    ErrorText(message: message)
                }
            }

            field("Place name", error: nil) {
                TextField("", text: $place)
                    .inkField()
                    .accessibilityLabel("Place name")
                    .accessibilityIdentifier("form.place")
            }
        }
    }

    private func field<Content: View>(_ label: String, error: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: label).capsLabel().accessibilityHidden(true)
            content()
            if let error {
                ErrorText(message: error)
            }
        }
    }

    // MARK: Actions

    /// Reads where and when from the original, then shrinks it; the upload copy has no EXIF.
    private func process(_ original: Data) async {
        processingPhoto = true
        fieldErrors["before"] = nil
        note = nil
        let (metadata, upload) = await Task.detached(priority: .userInitiated) {
            (PhotoProcessing.readMetadata(from: original), PhotoProcessing.prepareForUpload(original))
        }.value
        processingPhoto = false

        guard let upload, let preview = UIImage(data: upload) else {
            fieldErrors["before"] = "That photo couldn’t be read. Try another."
            return
        }
        photo = PreparedPhoto(data: upload, preview: preview)

        if pin == nil, let fromPhoto = metadata.pin?.rounded(), fromPhoto.isValid {
            pin = fromPhoto
            pinFocus += 1
            note = "Set from the photo"
            fieldErrors["location"] = nil
        }
        if existing == nil, let ymd = metadata.date, let date = Format.date(fromYMD: ymd) {
            spottedOn = min(date, Date())
        }
    }

    private func useMyLocation() async {
        locating = true
        note = nil
        defer { locating = false }
        do {
            pin = try await locator.currentPin().rounded()
            pinFocus += 1
            fieldErrors["location"] = nil
        } catch let failure as LocationProvider.Failure {
            note = failure.message
        } catch {
            note = LocationProvider.Failure.unavailable.message
        }
    }

    private func save() async {
        banner = nil
        let ymd = Format.ymd(spottedOn)
        let errors = FormValidation.caseErrors(
            title: title,
            pin: pin,
            spottedOn: ymd,
            hasPhoto: photo != nil || existing != nil
        )
        fieldErrors = errors
        guard errors.isEmpty, let pin else {
            banner = FormValidation.firstMessage(errors)
            return
        }

        let fields = CaseFields(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            place: place.trimmingCharacters(in: .whitespacesAndNewlines),
            lat: pin.latitude,
            lng: pin.longitude,
            kind: kind.rawValue,
            spottedOn: ymd,
            diagnosis: diagnosis.trimmingCharacters(in: .whitespacesAndNewlines),
            before: photo?.data.base64EncodedString()
        )

        saving = true
        defer { saving = false }
        do {
            let saved: CaseFile
            if let existing {
                let id = existing.id
                saved = try await model.run { client in try await client.updateCase(id: id, fields) }
            } else {
                saved = try await model.run { client in try await client.createCase(fields) }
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
