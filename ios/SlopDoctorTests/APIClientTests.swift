import XCTest
@testable import SlopDoctor

/// Answers every request from `handler` and remembers the last one.
final class StubURLProtocol: URLProtocol {
    struct Reply {
        var status: Int
        var body: String
    }

    nonisolated(unsafe) static var reply = Reply(status: 200, body: "{}")
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var lastBody: Data?

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        Self.lastBody = request.httpBody ?? Self.read(request.httpBodyStream)
        let reply = Self.reply
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url,
                statusCode: reply.status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
              )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream?) -> Data? {
        guard let stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16 * 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

final class APIClientTests: XCTestCase {
    private let base = URL(string: "http://localhost:5173")!
    private let token = String(repeating: "ab", count: 32)

    override func setUp() {
        super.setUp()
        StubURLProtocol.reply = .init(status: 200, body: "{}")
        StubURLProtocol.lastRequest = nil
        StubURLProtocol.lastBody = nil
    }

    private func client(token: String? = nil) -> APIClient {
        APIClient(baseURL: base, token: token, session: StubURLProtocol.session())
    }

    private func lastJSON() throws -> [String: Any] {
        let body = try XCTUnwrap(StubURLProtocol.lastBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    func testListCasesIsAPlainGet() async throws {
        StubURLProtocol.reply = .init(status: 200, body: "{\"cases\": [\(Samples.caseJSON)]}")
        let cases = try await client().listCases()
        XCTAssertEqual(cases.map(\.id), [7])
        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:5173/api/cases")
        XCTAssertNil(request.value(forHTTPHeaderField: "Content-Type"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testSignInPostsTheKey() async throws {
        StubURLProtocol.reply = .init(status: 200, body: "{\"token\":\"\(token)\"}")
        let received = try await client().signIn(key: "change-me")
        XCTAssertEqual(received, token)
        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/session")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(try lastJSON()["key"] as? String, "change-me")
    }

    func testWrongKeyCarriesTheServerMessage() async throws {
        StubURLProtocol.reply = .init(status: 401, body: "{\"error\":\"That key didn’t match.\"}")
        do {
            _ = try await client().signIn(key: "nope")
            XCTFail("Expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error.statusCode, 401)
            XCTAssertEqual(error.message, "That key didn’t match.")
            XCTAssertTrue(error.isUnauthorized)
        }
    }

    func testLockoutMessage() async throws {
        StubURLProtocol.reply = .init(status: 429, body: "{\"error\":\"Too many wrong keys. Try again in 15 minutes.\"}")
        do {
            _ = try await client().signIn(key: "nope")
            XCTFail("Expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error.statusCode, 429)
            XCTAssertEqual(error.message, "Too many wrong keys. Try again in 15 minutes.")
        }
    }

    func testCreateCaseSendsBearerJSONAndBase64Photo() async throws {
        StubURLProtocol.reply = .init(status: 201, body: "{\"case\": \(Samples.caseJSON), \"attempts\": []}")
        let photo = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
        let fields = CaseFields(
            title: "API case", place: "Corner", lat: 34.0522, lng: -118.2437, kind: "signage",
            spottedOn: "2026-11-20", diagnosis: "Melting.", before: photo.base64EncodedString()
        )
        let file = try await client(token: token).createCase(fields)
        XCTAssertEqual(file.record.id, 7)

        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/cases")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(token)")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let json = try lastJSON()
        XCTAssertEqual(json["title"] as? String, "API case")
        XCTAssertEqual(json["spotted_on"] as? String, "2026-11-20")
        XCTAssertEqual(json["kind"] as? String, "signage")
        XCTAssertEqual(json["lat"] as? Double ?? 0, 34.0522, accuracy: 1e-9)
        XCTAssertEqual(json["lng"] as? Double ?? 0, -118.2437, accuracy: 1e-9)
        let before = try XCTUnwrap(json["before"] as? String)
        XCTAssertEqual(Data(base64Encoded: before), photo)
    }

    func testUpdateCaseIsAPut() async throws {
        StubURLProtocol.reply = .init(status: 200, body: Samples.caseFileJSON)
        let fields = CaseFields(
            title: "Renamed", place: "", lat: 1, lng: 2, kind: "menu",
            spottedOn: "2026-11-20", diagnosis: "", before: nil
        )
        _ = try await client(token: token).updateCase(id: 7, fields)
        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.path, "/api/cases/7")
        XCTAssertNil(try lastJSON()["before"], "No new photo keeps the old one")
    }

    func testDeleteSendsContentTypeWithoutABody() async throws {
        StubURLProtocol.reply = .init(status: 200, body: "{\"deleted\":7}")
        let deleted = try await client(token: token).deleteCase(id: 7)
        XCTAssertEqual(deleted, 7)
        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "DELETE")
        XCTAssertEqual(request.url?.path, "/api/cases/7")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(token)")
        XCTAssertTrue(StubURLProtocol.lastBody?.isEmpty ?? true)
    }

    func testAttemptEndpoints() async throws {
        StubURLProtocol.reply = .init(status: 201, body: Samples.caseFileJSON)
        let fields = AttemptFields(attemptedOn: "2026-11-21", worked: false, notes: "Worse.", image: nil)
        let added = try await client(token: token).addAttempt(caseID: 7, fields)
        XCTAssertEqual(added.attempts.count, 2)
        var request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/cases/7/attempts")
        let json = try lastJSON()
        XCTAssertEqual(json["worked"] as? Bool, false)
        XCTAssertEqual(json["attempted_on"] as? String, "2026-11-21")
        XCTAssertEqual(json["notes"] as? String, "Worse.")

        StubURLProtocol.reply = .init(status: 200, body: Samples.caseFileJSON)
        _ = try await client(token: token).updateAttempt(caseID: 7, attemptID: 12, fields)
        request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.path, "/api/cases/7/attempts/12")

        _ = try await client(token: token).deleteAttempt(caseID: 7, attemptID: 12)
        request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "DELETE")
        XCTAssertEqual(request.url?.path, "/api/cases/7/attempts/12")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
    }

    func testSessionCheckSendsTheBearer() async throws {
        StubURLProtocol.reply = .init(status: 200, body: "{\"admin\":false}")
        let admin = try await client(token: token).checkSession()
        XCTAssertFalse(admin)
        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(token)")
    }

    func testValidationErrorsMapToFields() async throws {
        StubURLProtocol.reply = .init(
            status: 400,
            body: """
            {"error":"Give the case a name.","errors":{"title":"Give the case a name.","location":"Drop a pin on the map to say where it is.","before":"Add a photo of the slop."}}
            """
        )
        let fields = CaseFields(title: "", place: "", lat: 0, lng: 0, kind: "other", spottedOn: "", diagnosis: "", before: nil)
        do {
            _ = try await client(token: token).createCase(fields)
            XCTFail("Expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error.statusCode, 400)
            XCTAssertEqual(error.message, "Give the case a name.")
            XCTAssertEqual(error.fieldErrors["location"], "Drop a pin on the map to say where it is.")
            XCTAssertEqual(error.fieldErrors["before"], "Add a photo of the slop.")
            XCTAssertFalse(error.isUnauthorized)
        }
    }

    func testStaleTokenIsUnauthorized() async throws {
        StubURLProtocol.reply = .init(status: 401, body: "{\"error\":\"Sign in again.\"}")
        do {
            _ = try await client(token: token).deleteCase(id: 7)
            XCTFail("Expected an error")
        } catch let error as APIError {
            XCTAssertTrue(error.isUnauthorized)
            XCTAssertEqual(error.message, "Sign in again.")
        }
    }

    func testNonJSONFailureGetsAFallbackMessage() async throws {
        StubURLProtocol.reply = .init(status: 502, body: "<html>Bad gateway</html>")
        do {
            _ = try await client().listCases()
            XCTFail("Expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error.statusCode, 502)
            XCTAssertTrue(error.message.contains("502"))
            XCTAssertTrue(error.fieldErrors.isEmpty)
        }
    }

    func testUnexpectedSuccessBody() async throws {
        StubURLProtocol.reply = .init(status: 200, body: "{\"nope\":1}")
        do {
            _ = try await client().listCases()
            XCTFail("Expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error.message, "The server sent something unexpected.")
        }
    }

    func testResolvesRelativeURLs() {
        let api = APIClient(baseURL: base)
        XCTAssertEqual(
            api.resolve("/img/cases/1/before-ab.jpg")?.absoluteString,
            "http://localhost:5173/img/cases/1/before-ab.jpg"
        )
        XCTAssertNil(api.resolve(nil))
        XCTAssertNil(api.resolve(""))
        XCTAssertEqual(api.webURL(forCase: 7)?.absoluteString, "http://localhost:5173/case/7")
        XCTAssertEqual(
            APIClient(baseURL: APIClient.defaultBaseURL).webURL(forCase: 12)?.absoluteString,
            "https://slop-doctor.raptorz.workers.dev/case/12"
        )
    }

    func testTransportErrors() {
        XCTAssertTrue(APIError.transport(URLError(.cancelled)).isCancellation)
        XCTAssertTrue(APIError.transport(CancellationError()).isCancellation)
        let offline = APIError.transport(URLError(.notConnectedToInternet))
        XCTAssertNil(offline.statusCode)
        XCTAssertFalse(offline.isCancellation)
        XCTAssertFalse(offline.message.isEmpty)
    }
}
