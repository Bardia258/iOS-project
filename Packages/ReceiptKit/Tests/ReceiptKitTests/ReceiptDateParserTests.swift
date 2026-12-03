import XCTest
@testable import ReceiptKit

final class ReceiptDateParserTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Vancouver")!
        return calendar
    }()

    private var parser: ReceiptDateParser { ReceiptDateParser(calendar: calendar) }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testNumericFormats() {
        XCTAssertEqual(parser.parseDate(in: "11/14/2026"), date(2026, 11, 14))
        XCTAssertEqual(parser.parseDate(in: "2026-11-21"), date(2026, 11, 21))
        XCTAssertEqual(parser.parseDate(in: "11-14-26"), date(2026, 11, 14))
        XCTAssertEqual(parser.parseDate(in: "14.11.2026"), date(2026, 11, 14), "day first when first number > 12")
        XCTAssertEqual(parser.parseDate(in: "03/04/2026"), date(2026, 3, 4), "month first when ambiguous")
    }

    func testMonthNameFormats() {
        XCTAssertEqual(parser.parseDate(in: "Nov 28, 2026"), date(2026, 11, 28))
        XCTAssertEqual(parser.parseDate(in: "November 28 2026"), date(2026, 11, 28))
        XCTAssertEqual(parser.parseDate(in: "28 Nov 2026"), date(2026, 11, 28))
        XCTAssertEqual(parser.parseDate(in: "Sept. 3rd, 2026"), date(2026, 9, 3))
    }

    func testTimesOnTheSameLine() {
        XCTAssertEqual(parser.parseDate(in: "11/14/2026 17:42"), date(2026, 11, 14, 17, 42))
        XCTAssertEqual(parser.parseDate(in: "2026-11-21 7:30 PM"), date(2026, 11, 21, 19, 30))
        XCTAssertEqual(parser.parseDate(in: "Nov 28, 2026 12:05 a.m."), date(2026, 11, 28, 0, 5))
    }

    func testFindsDateBelowOtherLines() {
        let text = "SHOP\nTel 604-555-0142\nTotal 12.34\nDate: 2026/01/31"
        XCTAssertEqual(parser.parseDate(in: text), date(2026, 1, 31))
    }

    func testRejectsImpossibleOrNonDates() {
        XCTAssertNil(parser.parseDate(in: "02/30/2026"))
        XCTAssertNil(parser.parseDate(in: "13/13/2026"))
        XCTAssertNil(parser.parseDate(in: "Tel 604-555-0142"))
        XCTAssertNil(parser.parseDate(in: "TOTAL 12.34"))
        XCTAssertNil(parser.parseDate(in: "Novemberish 28 2026"))
        XCTAssertNil(parser.parseDate(in: ""))
    }
}
