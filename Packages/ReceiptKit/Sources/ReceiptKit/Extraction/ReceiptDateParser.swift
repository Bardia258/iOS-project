import Foundation

/// Finds the purchase date (and time, if printed) in receipt text.
///
/// Supported formats, with an optional time such as "17:42" or "7:30 PM" on
/// the same line:
/// - `2026-11-21` (year first)
/// - `11/14/2026`, `11-14-26`, `14.11.2026` (month first unless the first
///   number is over 12, since this app targets North American receipts)
/// - `Nov 28, 2026`, `November 28 2026`
/// - `28 Nov 2026`
///
/// Used by the basic parser and to turn the AI model's date text into a `Date`.
public struct ReceiptDateParser: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    /// The first date found, scanning lines from the top.
    public func parseDate(in text: String) -> Date? {
        for line in text.components(separatedBy: .newlines) {
            if let date = parseDate(inLine: line) { return date }
        }
        return nil
    }

    func parseDate(inLine line: String) -> Date? {
        guard var components = dateComponents(in: line) else { return nil }
        if let (hour, minute) = time(in: line) {
            components.hour = hour
            components.minute = minute
        }
        return validDate(from: components)
    }

    // MARK: - Patterns

    private static let months: [String: Int] = [
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
        "jul": 7, "aug": 8, "sep": 9, "sept": 9, "oct": 10, "nov": 11, "dec": 12,
    ]

    private func dateComponents(in line: String) -> DateComponents? {
        // Year first: 2026-11-21
        if let g = Self.firstMatch(#"\b(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\b"#, in: line) {
            return DateComponents(year: Int(g[0]), month: Int(g[1]), day: Int(g[2]))
        }
        // Numeric with year last: 11/14/2026, 14/11/26
        if let g = Self.firstMatch(#"\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})\b"#, in: line),
           let a = Int(g[0]), let b = Int(g[1]), var year = Int(g[2]) {
            if year < 100 { year += 2000 }
            let (month, day) = a > 12 ? (b, a) : (a, b)
            return DateComponents(year: year, month: month, day: day)
        }
        // Month name first: Nov 28, 2026
        if let g = Self.firstMatch(#"\b([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})\b"#, in: line),
           let month = Self.month(named: g[0]) {
            return DateComponents(year: Int(g[2]), month: month, day: Int(g[1]))
        }
        // Day first: 28 Nov 2026
        if let g = Self.firstMatch(#"\b(\d{1,2})\s+([A-Za-z]{3,9})\.?,?\s+(\d{4})\b"#, in: line),
           let month = Self.month(named: g[1]) {
            return DateComponents(year: Int(g[2]), month: month, day: Int(g[0]))
        }
        return nil
    }

    /// "17:42", "7:30 PM", "07:30:15 p.m."
    private func time(in line: String) -> (Int, Int)? {
        guard let g = Self.firstMatch(#"\b(\d{1,2}):(\d{2})(?::\d{2})?\s*([AaPp]\.?[Mm]\.?)?"#, in: line),
              var hour = Int(g[0]), let minute = Int(g[1])
        else { return nil }
        let meridiem = g[2].lowercased()
        if meridiem.hasPrefix("p"), hour < 12 { hour += 12 }
        if meridiem.hasPrefix("a"), hour == 12 { hour = 0 }
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return (hour, minute)
    }

    private static func month(named name: String) -> Int? {
        let key = name.lowercased()
        return months[key] ?? months[String(key.prefix(3))].flatMap {
            // Only accept a full name if it really is that month ("Novemb" no, "November" yes).
            fullMonthNames[$0 - 1].hasPrefix(key) ? $0 : nil
        }
    }

    private static let fullMonthNames = [
        "january", "february", "march", "april", "may", "june", "july",
        "august", "september", "october", "november", "december",
    ]

    /// Rejects impossible dates such as Feb 30, which `Calendar` would
    /// otherwise roll over into March.
    private func validDate(from components: DateComponents) -> Date? {
        guard let year = components.year, (2000...2100).contains(year),
              let month = components.month, (1...12).contains(month),
              let day = components.day,
              let date = calendar.date(from: components),
              calendar.component(.day, from: date) == day,
              calendar.component(.month, from: date) == month
        else { return nil }
        return date
    }

    /// Capture groups of the first match (missing optional groups become "").
    static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        else { return nil }
        return (1..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }
}
