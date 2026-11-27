import XCTest

/// End to end against a real local server seeded with `npm run seed` (three "Demo:" cases).
///
/// Environment for the test runner:
/// - SLOPDOCTOR_SERVER: e.g. http://localhost:5173 (the test is skipped without it)
/// - SLOPDOCTOR_KEY: the admin key
/// - SLOPDOCTOR_FIXTURES: absolute path to tests/fixtures
/// - SLOPDOCTOR_SCREENSHOTS: absolute folder for PNG screenshots (optional)
///
/// Uses exactly one wrong key: five lock the address out for 15 minutes.
final class SlopDoctorUITests: XCTestCase {
    private static let testTitle = "UI test case"
    private static let renamedTitle = "UI test case, renamed"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEndToEnd() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["SLOPDOCTOR_SERVER"], !server.isEmpty else {
            throw XCTSkip("Set SLOPDOCTOR_SERVER to run the UI tests against a local server.")
        }
        let key = try XCTUnwrap(env["SLOPDOCTOR_KEY"], "Set SLOPDOCTOR_KEY")
        let fixtures = try XCTUnwrap(env["SLOPDOCTOR_FIXTURES"], "Set SLOPDOCTOR_FIXTURES")
        let screenshots = env["SLOPDOCTOR_SCREENSHOTS"]

        // Whatever happens, leave no test case behind on the server.
        addTeardownBlock {
            await Self.deleteTestCases(server: server, key: key)
        }

        let app = XCUIApplication()
        app.launchEnvironment["SLOPDOCTOR_SERVER"] = server
        app.launchEnvironment["SLOPDOCTOR_RESET"] = "1"
        app.launchEnvironment["SLOPDOCTOR_TEST_PHOTO"] = (fixtures as NSString).appendingPathComponent("before-gps.jpg")
        app.launch()

        // ----- Home: the three demo cases -----
        XCTAssertTrue(app.buttons["caseRow"].firstMatch.waitForExistence(timeout: 30), "The case list loads")
        let search = field(app, "search")
        search.tap()
        search.typeText("demo")
        XCTAssertTrue(eventually { self.element(app, "filter.all").value as? String == "3" }, "Three demo cases")
        snapshot("home", folder: screenshots)

        // ----- The cured barista case -----
        element(app, "search.clear").tap()
        search.tap()
        search.typeText("barista")
        XCTAssertTrue(eventually { app.buttons.matching(identifier: "caseRow").count == 1 })
        app.buttons["caseRow"].firstMatch.tap()

        let caseTitle = element(app, "case.title")
        XCTAssertTrue(caseTitle.waitForExistence(timeout: 15))
        XCTAssertTrue(caseTitle.label.lowercased().contains("six-fingered barista poster"))
        XCTAssertTrue(element(app, "comparison").waitForExistence(timeout: 15), "Before/after comparison")
        XCTAssertTrue(eventually { self.attempts(app).count == 3 }, "Three attempts")
        XCTAssertTrue(element(app, "case.status").label.lowercased().contains("cured"))
        snapshot("case", folder: screenshots)
        goBack(app)

        // ----- Sign in: one wrong key, then the right one -----
        element(app, "search.clear").tap()
        element(app, "signIn").tap()
        let keyField = field(app, "signIn.key")
        XCTAssertTrue(keyField.waitForExistence(timeout: 10))
        keyField.tap()
        keyField.typeText("definitely-not-the-key")
        element(app, "signIn.submit").tap()
        let signInError = element(app, "signIn.error")
        XCTAssertTrue(signInError.waitForExistence(timeout: 15), "Wrong key is refused")
        XCTAssertTrue(signInError.label.contains("match"), signInError.label)
        snapshot("sign-in", folder: screenshots)

        keyField.tap()
        keyField.typeText(key)
        element(app, "signIn.submit").tap()
        XCTAssertTrue(element(app, "newCase").waitForExistence(timeout: 15), "Signed in")

        // ----- New case from the test photo: pin and date come from its EXIF -----
        element(app, "newCase").tap()
        let useTestPhoto = element(app, "photo.useTest")
        XCTAssertTrue(useTestPhoto.waitForExistence(timeout: 10))
        useTestPhoto.tap()
        let coordinates = element(app, "form.coordinates")
        XCTAssertTrue(eventually { coordinates.label.contains("34.04760") }, "Pin set from the photo: \(coordinates.label)")
        XCTAssertTrue(coordinates.label.contains("-118.26040"))
        XCTAssertTrue(element(app, "photo.preview").waitForExistence(timeout: 10))

        let titleField = field(app, "form.title")
        titleField.tap()
        titleField.typeText(Self.testTitle)
        snapshot("new-case", folder: screenshots)
        tapWhenEnabled(element(app, "form.save"))

        XCTAssertTrue(eventually(30) { caseTitle.exists && caseTitle.label.lowercased().contains("ui test case") }, "Opens the new case")
        XCTAssertTrue(element(app, "case.meta").label.lowercased().contains("oct 3, 2026"), "Date from the photo")
        XCTAssertTrue(element(app, "case.status").label.lowercased().contains("spotted"))
        XCTAssertTrue(element(app, "case.coordinates").label.contains("34.04760, -118.26040"))

        // ----- A failed attempt with notes -----
        element(app, "case.addAttempt").tap()
        let worked = app.switches["attempt.worked"].firstMatch
        XCTAssertTrue(worked.waitForExistence(timeout: 10))
        if worked.value as? String == "1" {
            worked.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        }
        XCTAssertTrue(eventually { worked.value as? String == "0" }, "Marked as not fixed")
        let notes = field(app, "attempt.notes")
        notes.tap()
        notes.typeText("Reprinted the hands. Still six fingers.")
        snapshot("attempt", folder: screenshots)
        tapWhenEnabled(element(app, "attempt.save"))
        XCTAssertTrue(eventually(30) { self.element(app, "case.status").label.lowercased().contains("in treatment") }, "In treatment")

        // ----- A fixed attempt with the test photo -----
        element(app, "case.addAttempt").tap()
        XCTAssertTrue(element(app, "photo.useTest").waitForExistence(timeout: 10))
        element(app, "photo.useTest").tap()
        XCTAssertTrue(element(app, "photo.preview").waitForExistence(timeout: 15))
        XCTAssertEqual(app.switches["attempt.worked"].firstMatch.value as? String, "1", "New attempts start as fixed")
        tapWhenEnabled(element(app, "attempt.save"))
        XCTAssertTrue(eventually(30) { self.element(app, "case.status").label.lowercased().contains("cured") }, "Cured")
        XCTAssertTrue(eventually { self.attempts(app).count == 2 })
        XCTAssertTrue(element(app, "comparison").exists)
        snapshot("cured", folder: screenshots)

        // ----- Rename -----
        element(app, "case.edit").tap()
        let editTitle = field(app, "form.title")
        XCTAssertTrue(editTitle.waitForExistence(timeout: 10))
        editTitle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        editTitle.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: Self.testTitle.count + 5))
        editTitle.typeText(Self.renamedTitle)
        tapWhenEnabled(element(app, "form.save"))
        XCTAssertTrue(eventually(30) { caseTitle.label.lowercased().contains("renamed") }, "Renamed: \(caseTitle.label)")

        // ----- Delete -----
        element(app, "case.delete").tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Delete"].tap()
        XCTAssertTrue(element(app, "newCase").waitForExistence(timeout: 30), "Back on the map")
        search.tap()
        search.typeText("UI test case")
        XCTAssertTrue(eventually { self.element(app, "filter.all").value as? String == "0" }, "The test case is gone")
        element(app, "search.clear").tap()

        // ----- Sign out -----
        element(app, "account.menu").tap()
        let signOut = app.buttons["Sign out"].firstMatch
        XCTAssertTrue(signOut.waitForExistence(timeout: 10))
        signOut.tap()
        XCTAssertTrue(element(app, "signIn").waitForExistence(timeout: 10), "Signed out")
    }

    // MARK: Helpers

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// A text input by identifier. Typed on purpose: a plain identifier lookup can also match
    /// a keyboard key (the "search" return key), and typing into that fails.
    @MainActor
    private func field(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        let types = [
            XCUIElement.ElementType.textField,
            XCUIElement.ElementType.secureTextField,
            XCUIElement.ElementType.textView,
            XCUIElement.ElementType.searchField
        ].map { NSNumber(value: $0.rawValue) }
        let predicate = NSPredicate(format: "identifier == %@ AND elementType IN %@", identifier, types)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    @MainActor
    private func attempts(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "attempt")
    }

    @MainActor
    private func goBack(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Polls until the condition holds, letting the app run in between.
    @MainActor
    private func eventually(_ timeout: TimeInterval = 15, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return condition()
    }

    @MainActor
    private func tapWhenEnabled(_ button: XCUIElement, timeout: TimeInterval = 20) {
        XCTAssertTrue(button.waitForExistence(timeout: timeout), "Missing \(button)")
        XCTAssertTrue(eventually(timeout) { button.isEnabled }, "Still disabled: \(button)")
        button.tap()
    }

    @MainActor
    private func snapshot(_ name: String, folder: String?) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let folder, !folder.isEmpty else { return }
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
    }

    /// Deletes any case this test created, straight through the API.
    private static func deleteTestCases(server: String, key: String) async {
        guard let base = URL(string: server) else { return }
        let session = URLSession(configuration: .ephemeral)

        func request(_ method: String, _ path: String, token: String? = nil, body: Data? = nil) -> URLRequest? {
            guard let url = URL(string: path, relativeTo: base)?.absoluteURL else { return nil }
            var request = URLRequest(url: url)
            request.httpMethod = method
            if method != "GET" { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            request.httpBody = body
            return request
        }

        do {
            guard let list = request("GET", "/api/cases") else { return }
            let (listData, _) = try await session.data(for: list)
            let cases = (try JSONSerialization.jsonObject(with: listData) as? [String: Any])?["cases"] as? [[String: Any]] ?? []
            let leftovers = cases.filter { ($0["title"] as? String)?.hasPrefix(testTitle) == true }
                .compactMap { $0["id"] as? Int }
            guard !leftovers.isEmpty else { return }

            let keyBody = try JSONSerialization.data(withJSONObject: ["key": key])
            guard let signIn = request("POST", "/api/session", body: keyBody) else { return }
            let (tokenData, _) = try await session.data(for: signIn)
            guard let token = (try JSONSerialization.jsonObject(with: tokenData) as? [String: Any])?["token"] as? String
            else { return }

            for id in leftovers {
                if let delete = request("DELETE", "/api/cases/\(id)", token: token) {
                    _ = try? await session.data(for: delete)
                }
            }
        } catch {
            // Best effort: the assertions already report what went wrong.
        }
    }
}
