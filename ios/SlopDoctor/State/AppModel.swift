import Foundation
import Observation

/// App-wide state: which server, whether the owner is signed in, and the list of cases.
@Observable
@MainActor
final class AppModel {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    static let serverKey = "serverURL"

    private(set) var serverURL: URL
    private(set) var token: String?
    private(set) var cases: [SlopCase] = []
    private(set) var loadState: LoadState = .idle

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let session: URLSession

    init(
        defaults: UserDefaults = .standard,
        session: URLSession = APIClient.defaultSession,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.defaults = defaults
        self.session = session

        #if DEBUG
        if environment["SLOPDOCTOR_RESET"] == "1" {
            defaults.removeObject(forKey: Self.serverKey)
            Keychain.removeAll()
        }
        #endif

        var server = APIClient.defaultBaseURL
        if let saved = defaults.string(forKey: Self.serverKey),
           case .valid(let url) = ServerAddress.validate(saved) {
            server = url
        }

        #if DEBUG
        if let override = environment["SLOPDOCTOR_SERVER"], !override.isEmpty,
           let url = URL(string: override), url.scheme != nil, url.host() != nil {
            server = url
        }
        #endif

        serverURL = server
        token = Keychain.token(for: server)
    }

    var isOwner: Bool { token != nil }

    var isDefaultServer: Bool { serverURL == APIClient.defaultBaseURL }

    var client: APIClient {
        APIClient(baseURL: serverURL, token: token, session: session)
    }

    func imageURL(_ path: String?) -> URL? {
        client.resolve(path)
    }

    func cachedCase(id: Int) -> SlopCase? {
        cases.first { $0.id == id }
    }

    // MARK: Loading

    /// First load: drop a token the server no longer accepts, then fetch the cases.
    func start() async {
        await refresh()
        await verifySession()
    }

    func refresh() async {
        if cases.isEmpty { loadState = .loading }
        let server = serverURL
        do {
            let fresh = try await client.listCases()
            guard server == serverURL else { return }
            cases = CaseQuery.newestFirst(fresh)
            loadState = .loaded
        } catch let error as APIError {
            guard !error.isCancellation, server == serverURL else { return }
            loadState = .failed(error.message)
        } catch {
            guard server == serverURL else { return }
            loadState = .failed(error.localizedDescription)
        }
    }

    func verifySession() async {
        guard token != nil else { return }
        let server = serverURL
        // Network trouble keeps the token; only a definite "no" drops it.
        guard let admin = try? await client.checkSession(), server == serverURL else { return }
        if !admin { signOut() }
    }

    // MARK: Session

    func signIn(key: String) async throws {
        let server = serverURL
        let anonymous = APIClient(baseURL: server, token: nil, session: session)
        let newToken = try await anonymous.signIn(key: key)
        guard server == serverURL else { return }
        Keychain.setToken(newToken, for: server)
        token = newToken
    }

    func signOut() {
        Keychain.removeToken(for: serverURL)
        token = nil
    }

    /// Runs an owner-only request. A 401 means the token went stale: sign out locally and
    /// pass the error on so the screen can offer to sign in again.
    func run<T: Sendable>(_ operation: @Sendable (APIClient) async throws -> T) async throws -> T {
        guard token != nil else { throw APIError.signInRequired }
        let client = self.client
        do {
            return try await operation(client)
        } catch let error as APIError where error.isUnauthorized {
            if client.token == token { signOut() }
            throw error
        }
    }

    // MARK: Server

    func setServer(_ url: URL) {
        guard url != serverURL else { return }
        if url == APIClient.defaultBaseURL {
            defaults.removeObject(forKey: Self.serverKey)
        } else {
            defaults.set(url.absoluteString, forKey: Self.serverKey)
        }
        serverURL = url
        token = Keychain.token(for: url)
        cases = []
        loadState = .idle
    }

    // MARK: Local updates after a change

    func upsert(_ record: SlopCase) {
        if let index = cases.firstIndex(where: { $0.id == record.id }) {
            cases[index] = record
        } else {
            cases.append(record)
        }
        cases = CaseQuery.newestFirst(cases)
    }

    func remove(caseID: Int) {
        cases.removeAll { $0.id == caseID }
    }
}
