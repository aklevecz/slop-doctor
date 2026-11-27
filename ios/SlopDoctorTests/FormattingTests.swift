import XCTest
@testable import SlopDoctor

final class FormattingTests: XCTestCase {
    func testCaseNo() {
        XCTAssertEqual(Format.caseNo(7), "007")
        XCTAssertEqual(Format.caseNo(42), "042")
        XCTAssertEqual(Format.caseNo(123), "123")
        XCTAssertEqual(Format.caseNo(12345), "12345")
    }

    func testDisplayDate() {
        XCTAssertEqual(Format.displayDate("2026-11-04"), "Nov 4, 2026")
        XCTAssertEqual(Format.displayDate("2026-11-22"), "Nov 22, 2026")
        XCTAssertEqual(Format.displayDate("2026-01-01"), "Jan 1, 2026")
        XCTAssertEqual(Format.displayDate("2024-02-29"), "Feb 29, 2024")
        XCTAssertEqual(Format.displayDate("2026-10-03"), "Oct 3, 2026")
    }

    func testDisplayDateRejectsBadInput() {
        XCTAssertEqual(Format.displayDate(nil), "")
        XCTAssertEqual(Format.displayDate(""), "")
        XCTAssertEqual(Format.displayDate("2026-02-31"), "")
        XCTAssertEqual(Format.displayDate("2025-02-29"), "")
        XCTAssertEqual(Format.displayDate("2026-13-01"), "")
        XCTAssertEqual(Format.displayDate("2026-1-01"), "")
        XCTAssertEqual(Format.displayDate("2026-11-04T00:00"), "")
    }

    func testDisplayDateIgnoresTheTimeZone() {
        let original = NSTimeZone.default
        defer { NSTimeZone.default = original }
        for name in ["Pacific/Kiritimati", "America/Los_Angeles", "Pacific/Pago_Pago"] {
            NSTimeZone.default = TimeZone(identifier: name) ?? original
            XCTAssertEqual(Format.displayDate("2026-11-04"), "Nov 4, 2026", name)
        }
    }

    func testCoordinates() {
        XCTAssertEqual(Format.coordinates(34.0476, -118.2604), "34.04760, -118.26040")
        XCTAssertEqual(Format.coordinates(-33.8688, 151.2093), "-33.86880, 151.20930")
        XCTAssertEqual(Format.coordinates(0, 0), "0.00000, 0.00000")
    }

    func testYMDRoundTrip() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let date = try XCTUnwrap(Format.date(fromYMD: "2026-10-03", calendar: calendar))
        XCTAssertEqual(Format.ymd(date, calendar: calendar), "2026-10-03")
        XCTAssertNil(Format.date(fromYMD: "2026-02-30", calendar: calendar))
        XCTAssertTrue(Format.isValidYMD(Format.today()))
    }

    func testAPIDatesAreGregorianOnABuddhistCalendarDevice() throws {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = .current
        let picked = try XCTUnwrap(buddhist.date(from: DateComponents(year: 2569, month: 11, day: 26, hour: 12)))
        XCTAssertEqual(buddhist.component(.year, from: picked), 2569, "The device would show 2569")
        XCTAssertEqual(Format.ymd(picked), "2026-11-26", "The API gets the Gregorian date")

        let parsed = try XCTUnwrap(Format.date(fromYMD: "2026-11-26"))
        XCTAssertEqual(buddhist.component(.year, from: parsed), 2569)
        XCTAssertEqual(buddhist.component(.day, from: parsed), 26)
        XCTAssertEqual(Format.ymd(parsed), "2026-11-26")
    }

    func testJapaneseCalendarDevice() throws {
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = .current
        let picked = try XCTUnwrap(Format.date(fromYMD: "2026-10-03"))
        XCTAssertNotEqual(japanese.component(.year, from: picked), 2026)
        XCTAssertEqual(Format.ymd(picked), "2026-10-03")
    }

    func testExifDate() {
        XCTAssertEqual(PhotoProcessing.ymd(fromExif: "2026:10:03 14:22:01"), "2026-10-03")
        XCTAssertNil(PhotoProcessing.ymd(fromExif: "0000:00:00 00:00:00"))
        XCTAssertNil(PhotoProcessing.ymd(fromExif: "2026:13:03 14:22:01"))
        XCTAssertNil(PhotoProcessing.ymd(fromExif: "garbage"))
    }
}
