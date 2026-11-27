import MapKit
import SwiftUI

/// A case file: comparison, diagnosis, treatment log and location
/// (src/routes/case/[id]/+page.svelte), with the owner's edit controls.
struct CaseDetailView: View {
    let caseID: Int

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var file: CaseFile?
    @State private var loadError: String?
    /// The server says this case doesn't exist (deleted elsewhere).
    @State private var notFound = false
    @State private var actionError: String?
    /// The attempt picked from the log for the comparison.
    @State private var picked: Int?
    @State private var editing = false
    @State private var attemptSheet: AttemptSheet?
    @State private var confirmDeleteCase = false
    @State private var attemptToDelete: Attempt?
    @State private var confirmDeleteAttempt = false
    @State private var showSignIn = false
    @State private var busy = false
    @State private var photoFile: URL?

    private static let repareURL = URL(string: "https://getrepare.com")!

    enum AttemptSheet: Identifiable {
        case new
        case edit(Attempt, number: Int)

        var id: String {
            switch self {
            case .new: "new"
            case .edit(let attempt, _): "edit-\(attempt.id)"
            }
        }
    }

    private var record: SlopCase? {
        notFound ? nil : file?.record ?? model.cachedCase(id: caseID)
    }
    private var attempts: [Attempt] { file?.attempts ?? [] }

    var body: some View {
        Group {
            if notFound {
                VStack(alignment: .leading, spacing: 12) {
                    Text("No such case").pageHeading()
                        .accessibilityIdentifier("case.notFound")
                    Text("It may have been deleted.").font(.body)
                    Button("Back to the map") { dismiss() }
                        .buttonStyle(.ink)
                }
                .foregroundStyle(Theme.ink)
                .padding(Theme.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if let record {
                ScrollView {
                    content(record)
                        .padding(.horizontal, Theme.gutter)
                        .padding(.top, 16)
                        .padding(.bottom, 48)
                }
                .refreshable { await load() }
            } else if let loadError {
                VStack(alignment: .leading, spacing: 12) {
                    ErrorText(message: loadError)
                    Button("Try again") { Task { await load() } }
                        .buttonStyle(.ink)
                }
                .padding(Theme.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.background)
        .navigationTitle(record.map { Format.caseNo($0.id) } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let shareURL = model.client.webURL(forCase: caseID) {
                    ShareLink(item: shareURL) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share link")
                    .accessibilityIdentifier("case.share")
                }
                if model.isOwner, record != nil {
                    Button("Edit") { editing = true }
                        .buttonStyle(.inkGhost)
                        .accessibilityIdentifier("case.edit")
                }
            }
        }
        .task { await load() }
        .task(id: record?.beforeURL) { await preparePhotoFile() }
        .sheet(isPresented: $editing) {
            if let record {
                CaseFormView(mode: .edit(record)) { saved in
                    file = saved
                    model.upsert(saved.record)
                }
                .environment(model)
            }
        }
        .sheet(item: $attemptSheet) { sheet in
            if let record {
                attemptForm(sheet, record: record)
            }
        }
        .sheet(isPresented: $showSignIn) {
            SignInView().environment(model)
        }
        .alert("Delete this case and its photos?", isPresented: $confirmDeleteCase) {
            Button("Delete", role: .destructive) { Task { await deleteCase() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can’t be undone.")
        }
        .alert(deleteAttemptTitle, isPresented: $confirmDeleteAttempt) {
            Button("Delete", role: .destructive) {
                if let attempt = attemptToDelete {
                    Task { await deleteAttempt(attempt) }
                }
            }
            Button("Cancel", role: .cancel) { attemptToDelete = nil }
        } message: {
            Text("This can’t be undone.")
        }
    }

    private var deleteAttemptTitle: String {
        guard let attempt = attemptToDelete,
              let index = attempts.firstIndex(where: { $0.id == attempt.id })
        else { return "Delete this attempt?" }
        return "Delete attempt \(index + 1)?"
    }

    @ViewBuilder
    private func attemptForm(_ sheet: AttemptSheet, record: SlopCase) -> some View {
        let saved: (CaseFile) -> Void = { result in
            file = result
            model.upsert(result.record)
            picked = nil
        }
        switch sheet {
        case .new:
            AttemptFormView(record: record, existing: nil, number: attempts.count + 1, onSaved: saved)
                .environment(model)
        case .edit(let attempt, let number):
            AttemptFormView(record: record, existing: attempt, number: number, onSaved: saved)
                .environment(model)
        }
    }

    // MARK: Content

    private func content(_ record: SlopCase) -> some View {
        let shown = AfterPhoto.shown(in: attempts, picked: picked)
        let afterLabel = AfterPhoto.label(for: shown, in: attempts)
        let hasThumbs = attempts.contains(where: \.hasImage)

        return VStack(alignment: .leading, spacing: 0) {
            if let actionError {
                ErrorText(message: actionError)
                    .accessibilityIdentifier("case.error")
                    .padding(.bottom, 12)
            }

            header(record)

            BeforeAfterView(
                beforeURL: model.imageURL(record.beforeURL),
                afterURL: model.imageURL(shown?.imageURL),
                afterLabel: afterLabel,
                title: record.title
            )
            .padding(.vertical, 20)

            section("Diagnosis") {
                Text(verbatim: record.diagnosis.isEmpty ? "—" : record.diagnosis)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("case.diagnosis")
            }

            section("Treatment") {
                if attempts.isEmpty {
                    if file == nil {
                        ProgressView()
                    } else if !model.isOwner {
                        Text(verbatim: "—")
                    }
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(attempts.enumerated()), id: \.element.id) { index, attempt in
                            attemptRow(attempt, number: index + 1, shownID: shown?.id, hasThumbs: hasThumbs)
                        }
                    }
                }
                actions
            }

            section("Location") {
                MiniMap(record: record)
                    .id("\(record.lat),\(record.lng)")
                Button {
                    openInMaps(record)
                } label: {
                    Text(verbatim: "\(Format.coordinates(record.lat, record.lng)) ↗")
                        .capsLabel()
                        .underline()
                        .foregroundStyle(Theme.ink)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(Format.coordinates(record.lat, record.lng)) in Maps")
                .accessibilityIdentifier("case.coordinates")
            }
        }
        .foregroundStyle(Theme.ink)
        .disabled(busy)
    }

    private func header(_ record: SlopCase) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "\(Format.caseNo(record.id)) \(record.title)")
                .pageHeading()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("case.title")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                StatusBadge(status: record.status)
                    .accessibilityIdentifier("case.status")
                Text(verbatim: metaLine(record))
                    .capsLabel()
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("case.meta")
            }
        }
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rule() }
    }

    private func metaLine(_ record: SlopCase) -> String {
        var parts = [record.kind.label, Format.displayDate(record.spottedOn)]
        if !record.place.isEmpty { parts.append(record.place) }
        return parts.joined(separator: " · ")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Rule()
            Text(verbatim: title)
                .capsLabel()
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.bottom, 20)
    }

    private func attemptRow(_ attempt: Attempt, number: Int, shownID: Int?, hasThumbs: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if hasThumbs {
                if attempt.hasImage {
                    Button {
                        picked = attempt.id
                    } label: {
                        RemoteImage(url: model.imageURL(attempt.imageURL))
                            .frame(width: 60, height: 60)
                            .inkBorder()
                            .padding(.bottom, 6)
                            .overlay(alignment: .bottom) {
                                if shownID == attempt.id {
                                    Theme.ink.frame(height: 4)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Compare attempt \(number) with the original")
                    .accessibilityAddTraits(shownID == attempt.id ? .isSelected : [])
                    .accessibilityIdentifier("attempt.thumb.\(number)")
                } else {
                    Color.clear.frame(width: 60, height: 1)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Badge(text: attempt.worked ? "Fixed" : "Didn’t work", color: attempt.worked ? Theme.green : Theme.yellow)
                    Text(verbatim: "Attempt \(number) · \(Format.displayDate(attempt.attemptedOn))")
                        .capsLabel()
                }
                .accessibilityElement(children: .combine)
                if model.isOwner {
                    HStack(spacing: 16) {
                        Button("Edit") { attemptSheet = .edit(attempt, number: number) }
                            .accessibilityLabel("Edit attempt \(number)")
                            .accessibilityIdentifier("attempt.edit.\(number)")
                        Button("Delete") {
                            attemptToDelete = attempt
                            confirmDeleteAttempt = true
                        }
                        .accessibilityLabel("Delete attempt \(number)")
                        .accessibilityIdentifier("attempt.delete.\(number)")
                    }
                    .buttonStyle(TextLinkStyle())
                }
                if !attempt.notes.isEmpty {
                    Text(verbatim: attempt.notes)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("attempt")
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let photoFile {
                    ShareLink(item: photoFile) {
                        Text("Download photo")
                    }
                    .buttonStyle(.inkGhost)
                    .accessibilityIdentifier("case.download")
                }
                Button("Open Repare ↗") { openURL(Self.repareURL) }
                    .buttonStyle(.inkGhost)
                    .accessibilityIdentifier("case.repare")
            }
            if model.isOwner {
                HStack(spacing: 8) {
                    Button("Add attempt") { attemptSheet = .new }
                        .buttonStyle(.ink)
                        .accessibilityIdentifier("case.addAttempt")
                    Button("Delete case") { confirmDeleteCase = true }
                        .buttonStyle(.inkDanger)
                        .accessibilityIdentifier("case.delete")
                }
            }
        }
        .padding(.top, 8)
    }

    // MARK: Actions

    private func load() async {
        do {
            let fresh = try await model.client.caseFile(id: caseID)
            file = fresh
            loadError = nil
            model.upsert(fresh.record)
        } catch let error as APIError {
            if error.isCancellation { return }
            if error.statusCode == 404 {
                showNotFound()
                return
            }
            if file == nil && record == nil {
                loadError = error.message
            } else {
                actionError = error.message
            }
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// Saves the original photo to a file the share sheet can save or send.
    private func preparePhotoFile() async {
        guard let record, let url = model.imageURL(record.beforeURL) else {
            photoFile = nil
            return
        }
        do {
            let data = try await ImagePipeline.shared.data(for: url)
            let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
            let target = FileManager.default.temporaryDirectory
                .appending(path: "slop-case-\(Format.caseNo(record.id)).\(ext)")
            try data.write(to: target, options: .atomic)
            photoFile = target
        } catch {
            photoFile = nil
        }
    }

    private func deleteCase() async {
        let id = caseID
        busy = true
        defer { busy = false }
        do {
            _ = try await model.run { client in try await client.deleteCase(id: id) }
            model.remove(caseID: id)
            dismiss()
        } catch {
            handle(error)
        }
    }

    private func deleteAttempt(_ attempt: Attempt) async {
        let id = caseID
        let attemptID = attempt.id
        attemptToDelete = nil
        busy = true
        defer { busy = false }
        do {
            let fresh = try await model.run { client in
                try await client.deleteAttempt(caseID: id, attemptID: attemptID)
            }
            file = fresh
            model.upsert(fresh.record)
            if picked == attemptID { picked = nil }
            actionError = nil
        } catch {
            handle(error)
        }
    }

    private func handle(_ error: any Error) {
        guard let apiError = error as? APIError else {
            actionError = error.localizedDescription
            return
        }
        if apiError.isCancellation { return }
        if apiError.statusCode == 404 {
            // The case or the attempt is gone: reload, which shows "No such case" if needed.
            actionError = apiError.message
            Task { await load() }
            return
        }
        actionError = apiError.message
        if apiError.isUnauthorized { showSignIn = true }
    }

    /// Drops the stale copy and every control that would act on it.
    private func showNotFound() {
        model.remove(caseID: caseID)
        file = nil
        picked = nil
        editing = false
        attemptSheet = nil
        confirmDeleteCase = false
        confirmDeleteAttempt = false
        attemptToDelete = nil
        actionError = nil
        loadError = nil
        photoFile = nil
        notFound = true
    }

    private func openInMaps(_ record: SlopCase) {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "maps.apple.com"
        parts.path = "/"
        parts.queryItems = [
            URLQueryItem(name: "ll", value: "\(record.lat),\(record.lng)"),
            URLQueryItem(name: "q", value: "\(Format.caseNo(record.id)) \(record.title)"),
        ]
        if let url = parts.url { openURL(url) }
    }
}

/// A small fixed map with the case's pin.
private struct MiniMap: View {
    let record: SlopCase

    var body: some View {
        Map(
            initialPosition: .region(MKCoordinateRegion(
                center: record.coordinate,
                latitudinalMeters: 600,
                longitudinalMeters: 600
            )),
            interactionModes: []
        ) {
            Annotation(record.title, coordinate: record.coordinate, anchor: .center) {
                StatusMark(status: record.status, size: 22)
                    .shadow(color: Theme.ink, radius: 0, x: 2, y: 2)
            }
            .annotationTitles(.hidden)
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .frame(height: 220)
        .inkBorder()
        .accessibilityHidden(true)
    }
}
