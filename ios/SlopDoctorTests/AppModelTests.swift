import XCTest
@testable import SlopDoctor

/// Holds the first request until the test releases it; later requests answer at once.
final class HeldURLProtocol: URLProtocol {
    nonisolated(unsafe) static var bodies: [String] = []
    nonisolated(unsafe) static var requestCount = 0
    nonisolated(unsafe) static var started = DispatchSemaphore(value: 0)
    nonisolated(unsafe) static var gate = DispatchSemaphore(value: 0)

    static func reset(bodies: [String]) {
        self.bodies = bodies
        requestCount = 0
        started = DispatchSemaphore(value: 0)
        gate = DispatchSemaphore(value: 0)
    }

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [HeldURLProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let index = Self.requestCount
        Self.requestCount += 1
        if index == 0 {
            Self.started.signal()
            _ = Self.gate.wait(timeout: .now() + 10)
        }
        let body = Self.bodies[min(index, Self.bodies.count - 1)]
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class AppModelTests: XCTestCase {
    /// Blocks until the held request has started. Synchronous on purpose: a semaphore wait
    /// isn't allowed directly in async code, so the test calls this from a detached task.
    private nonisolated static func waitForStart(_ started: DispatchSemaphore) -> Bool {
        started.wait(timeout: .now() + 10) == .success
    }

    private func listJSON(_ ids: [Int]) -> String {
        let cases = ids.map { id in
            Samples.caseJSON.replacingOccurrences(of: "\"id\": 7", with: "\"id\": \(id)")
        }
        return "{\"cases\": [\(cases.joined(separator: ","))]}"
    }

    @MainActor
    private func makeModel(session: URLSession) throws -> AppModel {
        let suite = "AppModelTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set("http://localhost:5173", forKey: AppModel.serverKey)
        return AppModel(defaults: defaults, session: session, environment: [:])
    }

    @MainActor
    func testRefreshInFlightDoesNotUndoALocalDelete() async throws {
        // The held list was read before the delete; the next one is after it.
        HeldURLProtocol.reset(bodies: [listJSON([1, 2]), listJSON([1])])
        let model = try makeModel(session: HeldURLProtocol.session())

        let refresh = Task { await model.refresh() }
        let started = HeldURLProtocol.started
        let didStart = await Task.detached { Self.waitForStart(started) }.value
        XCTAssertTrue(didStart, "The list request started")

        model.remove(caseID: 2)
        HeldURLProtocol.gate.signal()
        await refresh.value

        XCTAssertEqual(model.cases.map(\.id), [1], "The deleted case stays deleted")
        XCTAssertEqual(HeldURLProtocol.requestCount, 2, "The stale list was fetched again")
        XCTAssertEqual(model.loadState, .loaded)
    }

    @MainActor
    func testRefreshWithoutLocalChangesUsesTheResponse() async throws {
        HeldURLProtocol.reset(bodies: [listJSON([1, 2])])
        HeldURLProtocol.gate.signal()
        let model = try makeModel(session: HeldURLProtocol.session())
        await model.refresh()
        XCTAssertEqual(Set(model.cases.map(\.id)), [1, 2])
        XCTAssertEqual(HeldURLProtocol.requestCount, 1)
    }

    @MainActor
    func testUnitTestHostSkipsNetworkOnLaunch() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "AppModelTests.\(UUID().uuidString)"))
        let hosted = AppModel(defaults: defaults, environment: ["XCTestConfigurationFilePath": "/tmp/x"])
        XCTAssertTrue(hosted.isUnitTestHost)
        let uiTest = AppModel(
            defaults: defaults,
            environment: ["XCTestConfigurationFilePath": "/tmp/x", "SLOPDOCTOR_SERVER": "http://localhost:5173"]
        )
        XCTAssertFalse(uiTest.isUnitTestHost)
        XCTAssertFalse(AppModel(defaults: defaults, environment: [:]).isUnitTestHost)
    }

    @MainActor
    func testRevisionCountsLocalChanges() throws {
        let model = try makeModel(session: HeldURLProtocol.session())
        let before = model.revision
        model.upsert(Samples.record(id: 1))
        model.remove(caseID: 1)
        XCTAssertEqual(model.revision, before + 2)
        XCTAssertTrue(model.cases.isEmpty)
    }
}
