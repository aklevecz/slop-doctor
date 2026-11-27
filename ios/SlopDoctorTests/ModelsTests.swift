import XCTest
@testable import SlopDoctor

/// Response shapes as the server sends them (tests/e2e.mjs, JSON API section).
enum Samples {
    static let caseJSON = """
    {
      "id": 7,
      "title": "API case",
      "place": "Corner of 1st & Spring",
      "lat": 34.0522,
      "lng": -118.2437,
      "kind": "signage",
      "status": "treating",
      "spotted_on": "2026-11-20",
      "diagnosis": "Letters melt into the awning.",
      "before_url": "/img/cases/7/before-ab12cd34.jpg",
      "created_at": 1763600000000,
      "updated_at": 1763700000000
    }
    """

    static let caseFileJSON = """
    {
      "case": \(caseJSON),
      "attempts": [
        {
          "id": 11,
          "case_id": 7,
          "attempted_on": "2026-11-21",
          "worked": false,
          "notes": "Inpainted the awning. Worse.",
          "image_url": null,
          "created_at": 1763650000000
        },
        {
          "id": 12,
          "case_id": 7,
          "attempted_on": "2026-11-22",
          "worked": true,
          "notes": "",
          "image_url": "/img/cases/7/attempt-ef56ab78.jpg",
          "created_at": 1763660000000
        }
      ]
    }
    """

    static func record(
        id: Int,
        title: String = "Case",
        place: String = "",
        kind: CaseKind = .other,
        status: CaseStatus = .spotted,
        spottedOn: String = "2026-11-01",
        diagnosis: String = ""
    ) -> SlopCase {
        SlopCase(
            id: id, title: title, place: place, lat: 34, lng: -118, kind: kind, status: status,
            spottedOn: spottedOn, diagnosis: diagnosis, beforeURL: "/img/cases/\(id)/before.jpg",
            createdAt: 0, updatedAt: 0
        )
    }

    static func attempt(id: Int, worked: Bool, image: Bool) -> Attempt {
        Attempt(
            id: id, caseID: 1, attemptedOn: "2026-11-0\(min(id, 9))", worked: worked, notes: "",
            imageURL: image ? "/img/cases/1/attempt-\(id).jpg" : nil, createdAt: 0
        )
    }
}

final class ModelsTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testDecodesCaseList() throws {
        let list = try decode(CaseList.self, "{\"cases\": [\(Samples.caseJSON)]}")
        XCTAssertEqual(list.cases.count, 1)
        let c = try XCTUnwrap(list.cases.first)
        XCTAssertEqual(c.id, 7)
        XCTAssertEqual(c.title, "API case")
        XCTAssertEqual(c.place, "Corner of 1st & Spring")
        XCTAssertEqual(c.lat, 34.0522, accuracy: 1e-9)
        XCTAssertEqual(c.lng, -118.2437, accuracy: 1e-9)
        XCTAssertEqual(c.kind, .signage)
        XCTAssertEqual(c.status, .treating)
        XCTAssertEqual(c.spottedOn, "2026-11-20")
        XCTAssertEqual(c.diagnosis, "Letters melt into the awning.")
        XCTAssertEqual(c.beforeURL, "/img/cases/7/before-ab12cd34.jpg")
        XCTAssertEqual(c.createdAt, 1_763_600_000_000)
        XCTAssertEqual(c.updatedAt, 1_763_700_000_000)
    }

    func testDecodesCaseFileWithAttempts() throws {
        let file = try decode(CaseFile.self, Samples.caseFileJSON)
        XCTAssertEqual(file.record.id, 7)
        XCTAssertEqual(file.attempts.count, 2)
        let failed = file.attempts[0]
        XCTAssertEqual(failed.id, 11)
        XCTAssertEqual(failed.caseID, 7)
        XCTAssertEqual(failed.attemptedOn, "2026-11-21")
        XCTAssertFalse(failed.worked)
        XCTAssertNil(failed.imageURL)
        XCTAssertFalse(failed.hasImage)
        XCTAssertTrue(file.attempts[1].worked)
        XCTAssertEqual(file.attempts[1].imageURL, "/img/cases/7/attempt-ef56ab78.jpg")
    }

    func testNewCaseHasNoAttempts() throws {
        let file = try decode(CaseFile.self, "{\"case\": \(Samples.caseJSON), \"attempts\": []}")
        XCTAssertTrue(file.attempts.isEmpty)
    }

    func testNullPhotoAndUnknownValuesDecode() throws {
        let json = Samples.caseJSON
            .replacingOccurrences(of: "\"/img/cases/7/before-ab12cd34.jpg\"", with: "null")
            .replacingOccurrences(of: "\"treating\"", with: "\"quarantined\"")
            .replacingOccurrences(of: "\"signage\"", with: "\"hologram\"")
        let c = try decode(SlopCase.self, json)
        XCTAssertNil(c.beforeURL)
        XCTAssertEqual(c.status, .unknown("quarantined"))
        XCTAssertEqual(c.status.label, "quarantined")
        XCTAssertEqual(c.kind, .unknown("hologram"))
        XCTAssertEqual(c.kind.label, "Other")
        XCTAssertEqual(c.kind.editable, .other)
    }

    func testOtherResponses() throws {
        XCTAssertEqual(try decode(TokenResponse.self, "{\"token\":\"\(String(repeating: "a", count: 64))\"}").token.count, 64)
        XCTAssertTrue(try decode(SessionStatus.self, "{\"admin\":true}").admin)
        XCTAssertEqual(try decode(DeletedResponse.self, "{\"deleted\":7}").deleted, 7)
        let error = try decode(ErrorBody.self, "{\"error\":\"Give the case a name.\",\"errors\":{\"title\":\"Give the case a name.\"}}")
        XCTAssertEqual(error.errors?["title"], "Give the case a name.")
    }

    func testLabelsMatchTheWeb() {
        XCTAssertEqual(CaseStatus.known.map(\.label), ["Spotted", "In treatment", "Cured"])
        XCTAssertEqual(CaseKind.known.map(\.rawValue), [
            "billboard", "poster", "signage", "menu", "packaging", "mural", "screen", "other",
        ])
        XCTAssertEqual(CaseKind.poster.label, "Poster or flyer")
        XCTAssertEqual(CaseKind.signage.label, "Storefront or signage")
        XCTAssertEqual(CaseKind.mural.label, "Mural or wrap")
        XCTAssertEqual(CaseKind.screen.label, "Screen or display")
    }

    func testEncodesRequestBodiesInSnakeCase() throws {
        let fields = CaseFields(
            title: "T", place: "P", lat: 1.5, lng: -2.25, kind: "menu",
            spottedOn: "2026-11-20", diagnosis: "D", before: nil
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(fields)) as? [String: Any]
        )
        XCTAssertEqual(object["spotted_on"] as? String, "2026-11-20")
        XCTAssertNil(object["before"], "No photo leaves the field out")
        XCTAssertEqual(object["lat"] as? Double, 1.5)

        let attempt = AttemptFields(attemptedOn: "2026-11-21", worked: true, notes: "", image: nil)
        let attemptObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(attempt)) as? [String: Any]
        )
        XCTAssertEqual(attemptObject["attempted_on"] as? String, "2026-11-21")
        XCTAssertEqual(attemptObject["worked"] as? Bool, true)
        XCTAssertNil(attemptObject["image"])
    }
}
