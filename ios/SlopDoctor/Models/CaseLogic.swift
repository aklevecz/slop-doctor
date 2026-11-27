import Foundation

/// Which attempt the before/after comparison shows. Mirrors src/routes/case/[id]/+page.svelte:
/// the one picked from the log, else the latest that worked, else the latest with an image.
enum AfterPhoto {
    static func shown(in attempts: [Attempt], picked: Int?) -> Attempt? {
        let withImage = attempts.filter(\.hasImage)
        if let picked, let match = withImage.first(where: { $0.id == picked }) {
            return match
        }
        return withImage.last(where: { $0.worked }) ?? withImage.last
    }

    /// "After" when the shown attempt worked (or there is none), else "Attempt N".
    static func label(for shown: Attempt?, in attempts: [Attempt]) -> String {
        guard let shown, !shown.worked else { return "After" }
        let index = attempts.firstIndex(where: { $0.id == shown.id }) ?? 0
        return "Attempt \(index + 1)"
    }
}

/// The home list's filter, search and order. Mirrors src/routes/+page.svelte.
struct CaseQuery: Equatable, Sendable {
    var status: CaseStatus?
    var text: String = ""
    var oldestFirst = false

    /// Every typed word, lowercased.
    var terms: [String] {
        text.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    /// The order the server uses: newest sighting first, then highest id.
    static func newestFirst(_ cases: [SlopCase]) -> [SlopCase] {
        cases.sorted { a, b in
            if a.spottedOn != b.spottedOn { return a.spottedOn > b.spottedOn }
            return a.id > b.id
        }
    }

    /// Cases matching the search (every word must appear in the number, name, place,
    /// diagnosis or kind), ignoring the status filter.
    func matching(_ cases: [SlopCase]) -> [SlopCase] {
        let terms = self.terms
        guard !terms.isEmpty else { return cases }
        return cases.filter { c in
            let haystack = "\(Format.caseNo(c.id)) \(c.title) \(c.place) \(c.diagnosis) \(c.kind.label)"
                .lowercased()
            return terms.allSatisfy { haystack.contains($0) }
        }
    }

    /// What the list and the map show.
    func shown(_ cases: [SlopCase]) -> [SlopCase] {
        var list = Self.newestFirst(matching(cases))
        if let status { list = list.filter { $0.status == status } }
        return oldestFirst ? Array(list.reversed()) : list
    }

    /// Counts per status among the search matches, for the filter buttons.
    func counts(_ cases: [SlopCase]) -> [CaseStatus: Int] {
        var counts: [CaseStatus: Int] = [:]
        for status in CaseStatus.known { counts[status] = 0 }
        for c in matching(cases) { counts[c.status, default: 0] += 1 }
        return counts
    }
}

/// Client-side checks with the server's own messages (src/lib/server/cases.js and the API
/// endpoints). The server checks again; its messages are shown too.
enum FormValidation {
    /// The order the server reports fields in, used to pick the banner message.
    static let fieldOrder = ["title", "location", "spotted_on", "before", "image", "attempted_on", "form"]

    static let maxTitle = 120
    static let maxPlace = 160
    static let maxText = 5000

    static func caseErrors(title: String, pin: Pin?, spottedOn: String, hasPhoto: Bool) -> [String: String] {
        var errors: [String: String] = [:]
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors["title"] = "Give the case a name."
        }
        if pin?.isValid != true {
            errors["location"] = "Drop a pin on the map to say where it is."
        }
        if !Format.isValidYMD(spottedOn) {
            errors["spotted_on"] = "Pick the date it was spotted."
        }
        if !hasPhoto {
            errors["before"] = "Add a photo of the slop."
        }
        return errors
    }

    static func attemptErrors(attemptedOn: String, notes: String, hasImage: Bool) -> [String: String] {
        var errors: [String: String] = [:]
        if !Format.isValidYMD(attemptedOn) {
            errors["attempted_on"] = "Pick the date of the attempt."
        }
        if !hasImage && notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors["form"] = "Add a result image or some notes."
        }
        return errors
    }

    /// The first message in the server's field order.
    static func firstMessage(_ errors: [String: String]) -> String? {
        for key in fieldOrder {
            if let message = errors[key] { return message }
        }
        return errors.sorted { $0.key < $1.key }.first?.value
    }

    /// Cuts a field to its maximum length, as the web inputs' maxlength does.
    static func clamp(_ text: String, to max: Int) -> String {
        text.count > max ? String(text.prefix(max)) : text
    }
}

/// Checks a server address typed into Settings.
enum ServerAddress {
    enum Outcome: Equatable {
        case valid(URL)
        case invalid(String)
    }

    static func validate(_ text: String) -> Outcome {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullAddress = "Enter a full address, like https://example.com."
        guard
            let parts = URLComponents(string: trimmed),
            let scheme = parts.scheme?.lowercased(),
            let host = parts.host?.lowercased(),
            !host.isEmpty
        else { return .invalid(fullAddress) }
        guard scheme == "https" || scheme == "http" else { return .invalid(fullAddress) }
        guard parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.path.isEmpty || parts.path == "/"
        else { return .invalid("Enter just the server’s address, without a path.") }
        if scheme == "http" && !isLocal(host) {
            return .invalid("Use https. Plain http only works for localhost or a local network address.")
        }
        var clean = URLComponents()
        clean.scheme = scheme
        clean.host = host
        clean.port = parts.port
        guard let url = clean.url else { return .invalid(fullAddress) }
        return .valid(url)
    }

    /// localhost, *.local, or a loopback, private or link-local IPv4 address.
    static func isLocal(_ host: String) -> Bool {
        let host = host.lowercased()
        if host == "localhost" || host.hasSuffix(".local") || host == "::1" || host == "[::1]" {
            return true
        }
        let pieces = host.split(separator: ".", omittingEmptySubsequences: false)
        let octets = pieces.compactMap { Int($0) }
        guard pieces.count == 4, octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) else {
            return false
        }
        switch (octets[0], octets[1]) {
        case (127, _), (10, _), (192, 168), (169, 254), (172, 16...31):
            return true
        default:
            return false
        }
    }
}
