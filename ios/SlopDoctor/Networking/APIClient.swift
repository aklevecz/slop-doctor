import Foundation

/// A failed API call. `fieldErrors` maps a form field (title, location, spotted_on, before,
/// image, attempted_on, form) to the server's message for it.
struct APIError: Error, LocalizedError, Equatable, Sendable {
    /// The HTTP status, or nil when the server was never reached.
    var statusCode: Int?
    var message: String
    var fieldErrors: [String: String]
    /// The request was cancelled (the screen went away); nothing to show.
    var isCancellation: Bool

    init(statusCode: Int?, message: String, fieldErrors: [String: String] = [:], isCancellation: Bool = false) {
        self.statusCode = statusCode
        self.message = message
        self.fieldErrors = fieldErrors
        self.isCancellation = isCancellation
    }

    var errorDescription: String? { message }

    /// The token is missing or no longer good (the admin key changed).
    var isUnauthorized: Bool { statusCode == 401 }

    static let signInRequired = APIError(statusCode: 401, message: "Sign in again.")

    /// Maps a URLSession failure to something a person can act on.
    static func transport(_ error: any Error) -> APIError {
        if error is CancellationError {
            return APIError(statusCode: nil, message: "Cancelled.", isCancellation: true)
        }
        guard let urlError = error as? URLError else {
            return APIError(statusCode: nil, message: "The server couldn’t be reached. Try again.")
        }
        switch urlError.code {
        case .cancelled:
            return APIError(statusCode: nil, message: "Cancelled.", isCancellation: true)
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            return APIError(statusCode: nil, message: "You’re offline. Check the connection and try again.")
        case .timedOut:
            return APIError(statusCode: nil, message: "The server took too long to answer. Try again.")
        case .appTransportSecurityRequiresSecureConnection, .secureConnectionFailed,
             .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid,
             .serverCertificateHasUnknownRoot:
            return APIError(statusCode: nil, message: "A secure connection to the server couldn’t be made.")
        default:
            return APIError(statusCode: nil, message: "The server couldn’t be reached. Try again.")
        }
    }
}

enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}

/// The Slop Doctor JSON API (src/routes/api). A value type: build one per server and token.
struct APIClient: Sendable {
    static let defaultBaseURL = URL(string: "https://slop-doctor.raptorz.workers.dev")!

    /// API responses are `no-store`; keep them out of any cache.
    static let defaultSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 60
        return URLSession(configuration: config)
    }()

    let baseURL: URL
    let token: String?
    let session: URLSession

    init(baseURL: URL, token: String? = nil, session: URLSession = APIClient.defaultSession) {
        self.baseURL = baseURL
        self.token = token
        self.session = session
    }

    // MARK: URLs

    /// Turns a relative "/img/…" path from the API into a full URL on this server.
    func resolve(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: path, relativeTo: baseURL)?.absoluteURL
    }

    /// The case's page on the web.
    func webURL(forCase id: Int) -> URL? {
        resolve("/case/\(id)")
    }

    // MARK: Endpoints

    func listCases() async throws -> [SlopCase] {
        try await send(makeRequest(.get, "/api/cases"), as: CaseList.self).cases
    }

    func caseFile(id: Int) async throws -> CaseFile {
        try await send(makeRequest(.get, "/api/cases/\(id)"), as: CaseFile.self)
    }

    /// Exchanges the admin key for a bearer token.
    func signIn(key: String) async throws -> String {
        let body = try encode(SignInBody(key: key))
        return try await send(makeRequest(.post, "/api/session", body: body), as: TokenResponse.self).token
    }

    /// Whether this client's token is still accepted.
    func checkSession() async throws -> Bool {
        try await send(makeRequest(.get, "/api/session"), as: SessionStatus.self).admin
    }

    func createCase(_ fields: CaseFields) async throws -> CaseFile {
        let body = try encode(fields)
        return try await send(makeRequest(.post, "/api/cases", body: body), as: CaseFile.self)
    }

    func updateCase(id: Int, _ fields: CaseFields) async throws -> CaseFile {
        let body = try encode(fields)
        return try await send(makeRequest(.put, "/api/cases/\(id)", body: body), as: CaseFile.self)
    }

    /// Returns the deleted case's id.
    func deleteCase(id: Int) async throws -> Int {
        try await send(makeRequest(.delete, "/api/cases/\(id)"), as: DeletedResponse.self).deleted
    }

    func addAttempt(caseID: Int, _ fields: AttemptFields) async throws -> CaseFile {
        let body = try encode(fields)
        return try await send(makeRequest(.post, "/api/cases/\(caseID)/attempts", body: body), as: CaseFile.self)
    }

    func updateAttempt(caseID: Int, attemptID: Int, _ fields: AttemptFields) async throws -> CaseFile {
        let body = try encode(fields)
        return try await send(
            makeRequest(.put, "/api/cases/\(caseID)/attempts/\(attemptID)", body: body),
            as: CaseFile.self
        )
    }

    func deleteAttempt(caseID: Int, attemptID: Int) async throws -> CaseFile {
        try await send(makeRequest(.delete, "/api/cases/\(caseID)/attempts/\(attemptID)"), as: CaseFile.self)
    }

    // MARK: Plumbing

    /// Every changing request says it is JSON, a body-less DELETE included: the server's
    /// cross-site guard refuses a DELETE that has neither an Origin nor a Content-Type.
    func makeRequest(_ method: HTTPMethod, _ path: String, body: Data? = nil) throws -> URLRequest {
        guard let url = URL(string: path, relativeTo: baseURL)?.absoluteURL else {
            throw APIError(statusCode: nil, message: "The server address isn’t valid.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if method != .get {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = body
        return request
    }

    func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        do {
            return try encoder.encode(value)
        } catch {
            throw APIError(statusCode: nil, message: "The request couldn’t be prepared.")
        }
    }

    private func send<T: Decodable & Sendable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch {
            throw APIError.transport(error)
        }
        let (data, response) = result
        guard let http = response as? HTTPURLResponse else {
            throw APIError(statusCode: nil, message: "The server sent something unexpected.")
        }
        return try Self.decode(type, from: data, status: http.statusCode)
    }

    /// Decodes a success body, or turns `{ error, errors }` into an APIError.
    static func decode<T: Decodable>(_ type: T.Type, from data: Data, status: Int) throws -> T {
        let decoder = JSONDecoder()
        guard (200..<300).contains(status) else {
            let body = try? decoder.decode(ErrorBody.self, from: data)
            let message = body?.error.flatMap { $0.isEmpty ? nil : $0 }
                ?? fallbackMessage(status: status)
            throw APIError(statusCode: status, message: message, fieldErrors: body?.errors ?? [:])
        }
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw APIError(statusCode: status, message: "The server sent something unexpected.")
        }
    }

    private static func fallbackMessage(status: Int) -> String {
        switch status {
        case 401: "Sign in again."
        case 404: "Not found."
        case 413: "That request is too large."
        case 429: "Too many tries. Wait a while and try again."
        default: "Something went wrong (HTTP \(status)). Try again."
        }
    }
}
