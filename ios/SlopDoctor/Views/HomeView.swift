import MapKit
import SwiftUI

/// The map and the list of every case (src/routes/+page.svelte).
struct HomeView: View {
    @Environment(AppModel.self) private var model

    @State private var path: [Int] = []
    @State private var query = CaseQuery()
    @State private var selectedID: Int?
    @State private var mapPosition: MapCameraPosition = .automatic
    @State private var showSignIn = false
    @State private var showNewCase = false
    @State private var showSettings = false
    @State private var openAfterCreate: Int?

    private var shown: [SlopCase] { query.shown(model.cases) }
    private var matching: [SlopCase] { query.matching(model.cases) }

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    CasesMap(
                        cases: shown,
                        selectedID: $selectedID,
                        position: $mapPosition,
                        imageURL: { model.imageURL($0) }
                    )
                    .frame(height: max(220, geometry.size.height * 0.42))
                    Rule()
                    ScrollView {
                        listContent
                    }
                    .scrollDismissesKeyboard(.immediately)
                    .refreshable {
                        await model.refresh()
                    }
                }
            }
            .background(Theme.background)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .navigationDestination(for: Int.self) { id in
                CaseDetailView(caseID: id)
            }
        }
        .task {
            await model.start()
        }
        .onChange(of: model.serverURL) { _, _ in
            selectedID = nil
            path = []
            mapPosition = .automatic
            Task { await model.refresh() }
        }
        .onChange(of: query.text) { _, text in
            if text.count > 100 { query.text = String(text.prefix(100)) }
        }
        .onChange(of: model.cases.map(\.id)) { _, _ in
            // Re-fit the map when cases arrive; keep the view if one is selected.
            if selectedID == nil { mapPosition = .automatic }
        }
        .sheet(isPresented: $showSignIn) {
            SignInView().environment(model)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environment(model)
        }
        .sheet(isPresented: $showNewCase, onDismiss: {
            if let id = openAfterCreate {
                openAfterCreate = nil
                path.append(id)
            }
        }) {
            CaseFormView(mode: .create) { file in
                model.upsert(file.record)
                openAfterCreate = file.record.id
            }
            .environment(model)
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            BrandMark()
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if model.isOwner {
                Button("New case") { showNewCase = true }
                    .buttonStyle(.ink)
                    .accessibilityIdentifier("newCase")
            } else {
                Button("Sign in") { showSignIn = true }
                    .buttonStyle(.inkGhost)
                    .accessibilityIdentifier("signIn")
            }
            Menu {
                if model.isOwner {
                    Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right") {
                        model.signOut()
                    }
                    .accessibilityIdentifier("signOut")
                }
                Button("Server settings", systemImage: "server.rack") { showSettings = true }
                    .accessibilityIdentifier("settings")
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .frame(minWidth: 32, minHeight: 32)
            }
            .accessibilityLabel("More")
            .accessibilityIdentifier("account.menu")
        }
    }

    // MARK: List

    @ViewBuilder
    private var listContent: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            filters
            if !model.cases.isEmpty {
                searchRow
            }
            if case .failed(let message) = model.loadState, !model.cases.isEmpty {
                HStack {
                    ErrorText(message: message)
                    Spacer()
                    Button("Retry") { Task { await model.refresh() } }
                        .buttonStyle(.inkGhost)
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 10)
                Rule()
            }
            rows
        }
    }

    private var filters: some View {
        let counts = query.counts(model.cases)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                filterButton(nil, count: matching.count)
                VRule()
                filterButton(.spotted, count: counts[.spotted] ?? 0)
            }
            Rule()
            HStack(spacing: 0) {
                filterButton(.treating, count: counts[.treating] ?? 0)
                VRule()
                filterButton(.cured, count: counts[.cured] ?? 0)
            }
            Rule()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func filterButton(_ status: CaseStatus?, count: Int) -> some View {
        let selected = query.status == status
        let name = status?.label ?? "All"
        return Button {
            withAnimation(.snappy) {
                query.status = (status == nil || selected) ? nil : status
                selectedID = nil
            }
        } label: {
            HStack(spacing: 7) {
                if let status {
                    StatusMark(status: status, size: 11, outline: selected ? Theme.background : Theme.ink)
                }
                Text(verbatim: name).capsLabel().lineLimit(1)
                Spacer(minLength: 4)
                Text(verbatim: String(count))
                    .font(.subheadline.weight(.black))
                    .monospacedDigit()
            }
            .padding(.horizontal, Theme.gutter)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(selected ? Theme.background : Theme.ink)
            .background(selected ? Theme.ink : Theme.background)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(String(count))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("filter.\(status?.rawValue ?? "all")")
    }

    private var searchRow: some View {
        HStack(spacing: 0) {
            Text("Search").capsLabel()
                .padding(.trailing, 10)
                .accessibilityHidden(true)
            TextField("Name, place, diagnosis…", text: $query.text)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityLabel("Search cases")
                .accessibilityIdentifier("search")
            if !query.text.isEmpty {
                Button {
                    query.text = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("search.clear")
            }
            VRule()
            Button {
                query.oldestFirst.toggle()
            } label: {
                Text(query.oldestFirst ? "Oldest" : "Newest")
                    .capsLabel()
                    .padding(.horizontal, 12)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(query.oldestFirst ? "Order: oldest first" : "Order: newest first")
            .accessibilityIdentifier("sort")
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, Theme.gutter)
        .frame(minHeight: 44)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { Rule() }
    }

    @ViewBuilder
    private var rows: some View {
        if model.cases.isEmpty {
            switch model.loadState {
            case .idle, .loading:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading cases…").capsLabel()
                }
                .padding(Theme.gutter)
            case .failed(let message):
                VStack(alignment: .leading, spacing: 12) {
                    ErrorText(message: message)
                        .accessibilityIdentifier("home.error")
                    Button("Try again") { Task { await model.refresh() } }
                        .buttonStyle(.ink)
                        .accessibilityIdentifier("retry")
                }
                .padding(Theme.gutter)
            case .loaded:
                VStack(alignment: .leading, spacing: 12) {
                    Text("No cases yet").capsLabel()
                    if model.isOwner {
                        Button("New case") { showNewCase = true }.buttonStyle(.ink)
                    } else {
                        Button("Sign in") { showSignIn = true }.buttonStyle(.inkGhost)
                    }
                }
                .padding(Theme.gutter)
            }
        } else if shown.isEmpty {
            Text("No cases match")
                .capsLabel()
                .padding(Theme.gutter)
        } else {
            ForEach(shown) { record in
                CaseRow(
                    record: record,
                    imageURL: model.imageURL(record.beforeURL),
                    active: selectedID == record.id,
                    locate: { focus(on: record) }
                )
            }
        }
    }

    private func focus(on record: SlopCase) {
        selectedID = record.id
        withAnimation {
            mapPosition = .region(MKCoordinateRegion(
                center: record.coordinate,
                latitudinalMeters: 1200,
                longitudinalMeters: 1200
            ))
        }
    }
}

/// One case in the list: photo, number and name, status, kind and date.
private struct CaseRow: View {
    let record: SlopCase
    let imageURL: URL?
    let active: Bool
    let locate: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            NavigationLink(value: record.id) {
                HStack(spacing: 12) {
                    RemoteImage(url: imageURL)
                        .frame(width: 52, height: 52)
                        .inkBorder()
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "\(Format.caseNo(record.id)) \(record.title)")
                            .sectionHeading()
                            .underline(active)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            StatusBadge(status: record.status)
                            Text(verbatim: "\(record.kind.label) · \(Format.displayDate(record.spottedOn))")
                                .capsLabel()
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                .padding(.leading, Theme.gutter)
                .padding(.trailing, 12)
                .foregroundStyle(Theme.ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "\(Format.caseNo(record.id)) \(record.title), \(record.status.label), \(record.kind.label), \(Format.displayDate(record.spottedOn))"
            )
            .accessibilityIdentifier("caseRow")

            VRule()
            Button(action: locate) {
                Image(systemName: "scope")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show \(record.title) on the map")
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { Rule() }
    }
}
