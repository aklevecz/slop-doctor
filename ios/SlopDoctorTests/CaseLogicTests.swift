import XCTest
@testable import SlopDoctor

final class AfterPhotoTests: XCTestCase {
    func testNoAttemptsShowsNothing() {
        XCTAssertNil(AfterPhoto.shown(in: [], picked: nil))
        XCTAssertEqual(AfterPhoto.label(for: nil, in: []), "After")
    }

    func testPrefersTheLatestThatWorked() {
        let attempts = [
            Samples.attempt(id: 1, worked: false, image: true),
            Samples.attempt(id: 2, worked: true, image: true),
            Samples.attempt(id: 3, worked: false, image: true),
        ]
        let shown = AfterPhoto.shown(in: attempts, picked: nil)
        XCTAssertEqual(shown?.id, 2)
        XCTAssertEqual(AfterPhoto.label(for: shown, in: attempts), "After")
    }

    func testFallsBackToTheLatestWithAnImage() {
        let attempts = [
            Samples.attempt(id: 1, worked: false, image: true),
            Samples.attempt(id: 2, worked: false, image: true),
            Samples.attempt(id: 3, worked: false, image: false),
        ]
        let shown = AfterPhoto.shown(in: attempts, picked: nil)
        XCTAssertEqual(shown?.id, 2)
        XCTAssertEqual(AfterPhoto.label(for: shown, in: attempts), "Attempt 2")
    }

    func testAWorkingAttemptWithoutAnImageIsSkipped() {
        // Like the demo barista case: failed with image, failed without, fixed with image.
        let attempts = [
            Samples.attempt(id: 1, worked: false, image: true),
            Samples.attempt(id: 2, worked: true, image: false),
        ]
        let shown = AfterPhoto.shown(in: attempts, picked: nil)
        XCTAssertEqual(shown?.id, 1)
        XCTAssertEqual(AfterPhoto.label(for: shown, in: attempts), "Attempt 1")
    }

    func testPickedAttemptWins() {
        let attempts = [
            Samples.attempt(id: 1, worked: false, image: true),
            Samples.attempt(id: 2, worked: false, image: false),
            Samples.attempt(id: 3, worked: true, image: true),
        ]
        let shown = AfterPhoto.shown(in: attempts, picked: 1)
        XCTAssertEqual(shown?.id, 1)
        XCTAssertEqual(AfterPhoto.label(for: shown, in: attempts), "Attempt 1")
        // A picked attempt without an image can't be shown; the default rule applies.
        XCTAssertEqual(AfterPhoto.shown(in: attempts, picked: 2)?.id, 3)
        XCTAssertEqual(AfterPhoto.shown(in: attempts, picked: 99)?.id, 3)
    }

    func testOnlyTextAttemptsShowNothing() {
        let attempts = [Samples.attempt(id: 1, worked: true, image: false)]
        XCTAssertNil(AfterPhoto.shown(in: attempts, picked: nil))
    }
}

final class CaseQueryTests: XCTestCase {
    private let cases = [
        Samples.record(id: 1, title: "Six-fingered barista poster", place: "Bus shelter at 5th & Main",
                       kind: .poster, status: .cured, spottedOn: "2026-11-01", diagnosis: "Hands melt into the cup."),
        Samples.record(id: 2, title: "Melted menu board", place: "Taco stand on Sunset",
                       kind: .menu, status: .treating, spottedOn: "2026-11-13", diagnosis: "Same plate everywhere."),
        Samples.record(id: 3, title: "Billboard with eleven fingers", place: "Above the 101",
                       kind: .billboard, status: .spotted, spottedOn: "2026-11-20", diagnosis: "Count the fingers."),
        Samples.record(id: 4, title: "Second sighting", place: "Above the 101",
                       kind: .billboard, status: .spotted, spottedOn: "2026-11-20", diagnosis: ""),
    ]

    func testNewestFirstBySpottedOnThenID() {
        XCTAssertEqual(CaseQuery().shown(cases).map(\.id), [4, 3, 2, 1])
        XCTAssertEqual(CaseQuery.newestFirst(cases.reversed()).map(\.id), [4, 3, 2, 1])
    }

    func testOldestFirstReverses() {
        var query = CaseQuery()
        query.oldestFirst = true
        XCTAssertEqual(query.shown(cases).map(\.id), [1, 2, 3, 4])
    }

    func testStatusFilter() {
        var query = CaseQuery()
        query.status = .spotted
        XCTAssertEqual(query.shown(cases).map(\.id), [4, 3])
        query.status = .cured
        XCTAssertEqual(query.shown(cases).map(\.id), [1])
    }

    func testSearchMatchesEveryWordAcrossFields() {
        var query = CaseQuery()
        query.text = "  FINGERS  "
        XCTAssertEqual(query.shown(cases).map(\.id), [3])
        query.text = "taco"
        XCTAssertEqual(query.shown(cases).map(\.id), [2], "place")
        query.text = "cup"
        XCTAssertEqual(query.shown(cases).map(\.id), [1], "diagnosis")
        query.text = "above sighting"
        XCTAssertEqual(query.shown(cases).map(\.id), [4], "every word must match")
        query.text = "003"
        XCTAssertEqual(query.shown(cases).map(\.id), [3], "case number")
        query.text = "menu"
        XCTAssertEqual(query.shown(cases).map(\.id), [2], "kind label")
        query.text = "nothing like this"
        XCTAssertTrue(query.shown(cases).isEmpty)
    }

    func testCountsFollowTheSearchNotTheFilter() {
        var query = CaseQuery()
        query.status = .cured
        query.text = "above"
        let counts = query.counts(cases)
        XCTAssertEqual(counts[.spotted], 2)
        XCTAssertEqual(counts[.treating], 0)
        XCTAssertEqual(counts[.cured], 0)
        XCTAssertEqual(query.matching(cases).count, 2)
        XCTAssertTrue(query.shown(cases).isEmpty)
    }
}

final class FormValidationTests: XCTestCase {
    func testCaseMessagesMatchTheServer() {
        let errors = FormValidation.caseErrors(title: "  ", pin: nil, spottedOn: "2026-02-31", hasPhoto: false)
        XCTAssertEqual(errors["title"], "Give the case a name.")
        XCTAssertEqual(errors["location"], "Drop a pin on the map to say where it is.")
        XCTAssertEqual(errors["spotted_on"], "Pick the date it was spotted.")
        XCTAssertEqual(errors["before"], "Add a photo of the slop.")
        XCTAssertEqual(FormValidation.firstMessage(errors), "Give the case a name.")
    }

    func testValidCase() {
        let errors = FormValidation.caseErrors(
            title: "Poster", pin: Pin(latitude: 34, longitude: -118), spottedOn: "2026-11-20", hasPhoto: true
        )
        XCTAssertTrue(errors.isEmpty)
        let outOfRange = FormValidation.caseErrors(
            title: "Poster", pin: Pin(latitude: 95, longitude: 0), spottedOn: "2026-11-20", hasPhoto: true
        )
        XCTAssertNotNil(outOfRange["location"])
    }

    func testAttemptNeedsAnImageOrNotes() {
        XCTAssertEqual(
            FormValidation.attemptErrors(attemptedOn: "2026-11-21", notes: "  ", hasImage: false)["form"],
            "Add a result image or some notes."
        )
        XCTAssertTrue(FormValidation.attemptErrors(attemptedOn: "2026-11-21", notes: "Tried.", hasImage: false).isEmpty)
        XCTAssertTrue(FormValidation.attemptErrors(attemptedOn: "2026-11-21", notes: "", hasImage: true).isEmpty)
        XCTAssertEqual(
            FormValidation.attemptErrors(attemptedOn: "", notes: "x", hasImage: false)["attempted_on"],
            "Pick the date of the attempt."
        )
    }

    func testClamp() {
        XCTAssertEqual(FormValidation.clamp(String(repeating: "Ü", count: 130), to: 120).count, 120)
        XCTAssertEqual(FormValidation.clamp("short", to: 120), "short")
    }
}

final class ServerAddressTests: XCTestCase {
    func testAcceptsHTTPSAndNormalises() {
        XCTAssertEqual(
            ServerAddress.validate(" https://Slop-Doctor.raptorz.workers.dev/ "),
            .valid(URL(string: "https://slop-doctor.raptorz.workers.dev")!)
        )
        XCTAssertEqual(
            ServerAddress.validate("https://example.com:8443"),
            .valid(URL(string: "https://example.com:8443")!)
        )
    }

    func testHTTPOnlyForLocalAddresses() {
        XCTAssertEqual(ServerAddress.validate("http://localhost:5173"), .valid(URL(string: "http://localhost:5173")!))
        XCTAssertEqual(ServerAddress.validate("http://192.168.1.20:5173"), .valid(URL(string: "http://192.168.1.20:5173")!))
        XCTAssertEqual(ServerAddress.validate("http://10.0.0.5"), .valid(URL(string: "http://10.0.0.5")!))
        XCTAssertEqual(ServerAddress.validate("http://172.20.1.1"), .valid(URL(string: "http://172.20.1.1")!))
        XCTAssertEqual(ServerAddress.validate("http://mac.local:5173"), .valid(URL(string: "http://mac.local:5173")!))
        if case .valid = ServerAddress.validate("http://example.com") { XCTFail("Plain http to the internet") }
        if case .valid = ServerAddress.validate("http://172.32.0.1") { XCTFail("Not a private range") }
    }

    func testRejectsJunk() {
        for text in ["", "slop-doctor.raptorz.workers.dev", "ftp://example.com", "https://example.com/path", "https://example.com/?q=1", "localhost:5173"] {
            if case .valid = ServerAddress.validate(text) { XCTFail("Accepted \(text)") }
        }
    }

    func testKeychainServiceIsPerHost() {
        XCTAssertNotEqual(
            Keychain.service(for: URL(string: "http://localhost:5173")!),
            Keychain.service(for: APIClient.defaultBaseURL)
        )
        XCTAssertNotEqual(
            Keychain.service(for: URL(string: "http://localhost:5173")!),
            Keychain.service(for: URL(string: "http://localhost:8787")!)
        )
    }
}
