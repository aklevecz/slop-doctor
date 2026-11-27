import Foundation

/// Text formats shared with the web app (src/lib/meta.js).
enum Format {
    private static let months = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ]

    /// 7 → "007"
    static func caseNo(_ id: Int) -> String {
        let digits = String(id)
        return digits.count >= 3 ? digits : String(repeating: "0", count: 3 - digits.count) + digits
    }

    /// The parts of a real calendar date written YYYY-MM-DD (so not 2026-02-31).
    static func ymdParts(_ text: String) -> (year: Int, month: Int, day: Int)? {
        let pieces = text.split(separator: "-", omittingEmptySubsequences: false)
        guard text.count == 10, pieces.count == 3,
              pieces[0].count == 4, pieces[1].count == 2, pieces[2].count == 2,
              pieces.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
              let year = Int(pieces[0]), let month = Int(pieces[1]), let day = Int(pieces[2]),
              (1...12).contains(month), day >= 1, day <= daysIn(month: month, year: year)
        else { return nil }
        return (year, month, day)
    }

    static func isValidYMD(_ text: String) -> Bool {
        ymdParts(text) != nil
    }

    /// "2026-11-04" → "Nov 4, 2026"; anything else → "". The same as the web's formatDate,
    /// which reads the date in UTC, so the day never shifts with the time zone.
    static func displayDate(_ ymd: String?) -> String {
        guard let ymd, let parts = ymdParts(ymd) else { return "" }
        return "\(months[parts.month - 1]) \(parts.day), \(parts.year)"
    }

    /// "34.04760, -118.26040"
    static func coordinates(_ lat: Double, _ lng: Double) -> String {
        String(format: "%.5f, %.5f", lat, lng)
    }

    /// The calendar for every date sent to the API or read from EXIF: Gregorian in the
    /// device's time zone, whatever calendar the device displays (Buddhist, Japanese, …).
    static var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// A day as YYYY-MM-DD, in the Gregorian calendar by default.
    static func ymd(_ date: Date, calendar: Calendar = Format.gregorian) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 1970
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        return String(format: "%04ld-%02ld-%02ld", year, month, day)
    }

    /// YYYY-MM-DD (Gregorian) → noon that day, for a date picker.
    static func date(fromYMD text: String, calendar: Calendar = Format.gregorian) -> Date? {
        guard let parts = ymdParts(text) else { return nil }
        return calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12))
    }

    /// Today on this device, as YYYY-MM-DD.
    static func today() -> String {
        ymd(Date())
    }

    private static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2:
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return leap ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }
}
