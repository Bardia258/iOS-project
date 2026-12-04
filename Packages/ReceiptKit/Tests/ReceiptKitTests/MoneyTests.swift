import XCTest
@testable import ReceiptKit

final class MoneyTests: XCTestCase {
    private let enCA = Locale(identifier: "en_CA")
    private let enUS = Locale(identifier: "en_US")
    private let frCA = Locale(identifier: "fr_CA")
    private let deDE = Locale(identifier: "de_DE")

    // MARK: - Formatting

    func testFormatsDollarsAndCents() {
        XCTAssertEqual(Money.format(cents: 123_456, currencyCode: "USD", locale: enUS), "$1,234.56")
        XCTAssertEqual(Money.format(cents: 5, currencyCode: "USD", locale: enUS), "$0.05")
        XCTAssertEqual(Money.format(cents: 0, currencyCode: "USD", locale: enUS), "$0.00")
    }

    func testFormatsNegativeAmounts() {
        let text = Money.format(cents: -250, currencyCode: "USD", locale: enUS)
        XCTAssertTrue(text.contains("2.50"), text)
        XCTAssertTrue(text.contains("-") || text.contains("\u{2212}") || text.contains("("), text)
    }

    func testFormatsUsingLocaleSeparators() {
        // fr_CA uses a comma for decimals and a (non-breaking) space for grouping.
        let text = Money.format(cents: 123_456, currencyCode: "CAD", locale: frCA)
        XCTAssertTrue(text.contains("234,56"), text)
    }

    func testDecimalFromCentsIsExact() {
        XCTAssertEqual(Money.decimal(fromCents: 1999), Decimal(string: "19.99"))
        XCTAssertEqual(Money.decimal(fromCents: -1), Decimal(string: "-0.01"))
    }

    // MARK: - Decimal and Double to cents

    func testDecimalToCents() {
        XCTAssertEqual(Money.cents(from: Decimal(string: "19.99")!), 1999)
        XCTAssertEqual(Money.cents(from: Decimal(string: "0")!), 0)
        XCTAssertEqual(Money.cents(from: Decimal(string: "-4.5")!), -450)
    }

    func testBankersRoundingGoesToEvenCentOnExactHalves() {
        XCTAssertEqual(Money.cents(from: Decimal(string: "0.125")!), 12)   // half -> even (down)
        XCTAssertEqual(Money.cents(from: Decimal(string: "0.135")!), 14)   // half -> even (up)
        XCTAssertEqual(Money.cents(from: Decimal(string: "2.625")!), 262)  // the bistro's GST
        XCTAssertEqual(Money.cents(from: Decimal(string: "-0.125")!), -12)
    }

    func testNonHalvesRoundToNearest() {
        XCTAssertEqual(Money.cents(from: Decimal(string: "0.1249")!), 12)
        XCTAssertEqual(Money.cents(from: Decimal(string: "0.1251")!), 13)
        XCTAssertEqual(Money.cents(from: Decimal(string: "1.789")!), 179)
    }

    func testDoubleToCentsAvoidsBinaryNoise() {
        XCTAssertEqual(Money.cents(from: 0.1 + 0.2), 30)
        XCTAssertEqual(Money.cents(from: 19.99), 1999)
        // 2.675 is stored as 2.67499999... in binary; we use the printed value.
        XCTAssertEqual(Money.cents(from: 2.675), 268)
        XCTAssertEqual(Money.cents(from: 2.665), 266)
    }

    func testRejectsNonFiniteAndHugeValues() {
        XCTAssertNil(Money.cents(from: Double.nan))
        XCTAssertNil(Money.cents(from: Double.infinity))
        XCTAssertNil(Money.cents(from: 1e20))
        XCTAssertNil(Money.cents(from: Decimal.nan))
    }

    // MARK: - Text to cents

    func testParsesPlainAndSymbolAmounts() {
        XCTAssertEqual(Money.cents(from: "12.34", locale: enCA), 1234)
        XCTAssertEqual(Money.cents(from: "$12.34", locale: enCA), 1234)
        XCTAssertEqual(Money.cents(from: "  CAD 4.50 ", locale: enCA), 450)
        XCTAssertEqual(Money.cents(from: "7", locale: enCA), 700)
        XCTAssertEqual(Money.cents(from: ".99", locale: enCA), 99)
        XCTAssertEqual(Money.cents(from: "12.", locale: enCA), 1200)
    }

    func testParsesGroupingSeparators() {
        XCTAssertEqual(Money.cents(from: "$1,234.56", locale: enCA), 123_456)
        XCTAssertEqual(Money.cents(from: "1,234,567", locale: enCA), 123_456_700)
        XCTAssertEqual(Money.cents(from: "1,234", locale: enCA), 123_400)
        XCTAssertEqual(Money.cents(from: "1.234,56 €", locale: deDE), 123_456)
        XCTAssertEqual(Money.cents(from: "1.234", locale: deDE), 123_400)
    }

    func testParsesCommaDecimals() {
        XCTAssertEqual(Money.cents(from: "12,99", locale: frCA), 1299)
        XCTAssertEqual(Money.cents(from: "12,99", locale: enCA), 1299) // 2 digits after: decimal
        XCTAssertEqual(Money.cents(from: "1,234", locale: frCA), 123)   // fr groups with spaces
    }

    func testThreeDecimalPricesRoundWithBankers() {
        XCTAssertEqual(Money.cents(from: "1.789", locale: enCA), 179) // fuel price per litre
        XCTAssertEqual(Money.cents(from: "0.125", locale: enCA), 12)
    }

    func testParsesNegativeForms() {
        XCTAssertEqual(Money.cents(from: "-3.00", locale: enCA), -300)
        XCTAssertEqual(Money.cents(from: "3.00-", locale: enCA), -300)
        XCTAssertEqual(Money.cents(from: "(3.00)", locale: enCA), -300)
        XCTAssertEqual(Money.cents(from: "-$3.00", locale: enCA), -300)
        XCTAssertEqual(Money.cents(from: "$-3.00", locale: enCA), -300)
        XCTAssertEqual(Money.cents(from: "\u{2212}3.00", locale: enCA), -300)
    }

    func testRejectsMalformedText() {
        XCTAssertNil(Money.cents(from: "", locale: enCA))
        XCTAssertNil(Money.cents(from: "abc", locale: enCA))
        XCTAssertNil(Money.cents(from: "$", locale: enCA))
        XCTAssertNil(Money.cents(from: ".", locale: enCA))
        XCTAssertNil(Money.cents(from: "1-2", locale: enCA))
        XCTAssertNil(Money.cents(from: "12.34.56", locale: enCA))   // bad grouping
        XCTAssertNil(Money.cents(from: "1,23,456.00", locale: enCA)) // bad grouping
        XCTAssertNil(Money.cents(from: "1.234,56.78", locale: enCA))
        XCTAssertNil(Money.cents(from: "999999999999999999", locale: enCA)) // out of range
        XCTAssertNil(Money.cents(from: "1e3", locale: enCA))
        XCTAssertNil(Money.cents(from: "12O5", locale: enCA))
        XCTAssertNil(Money.cents(from: "not $12.00", locale: enCA))
        XCTAssertNil(Money.cents(from: "12 34", locale: enCA))
    }

    func testRejectsOutOfRangeLineTotals() {
        XCTAssertEqual(Money.lineTotal(unitPriceCents: -125, quantity: 3), -375)
        XCTAssertNil(Money.lineTotal(unitPriceCents: Money.maxAbsCents, quantity: 2))
        XCTAssertNil(Money.lineTotal(unitPriceCents: Money.maxAbsCents, quantity: 999))
    }

    func testFormatThenParseRoundTrips() {
        for cents: Int64 in [0, 1, 99, 100, 1999, 123_456, 98_765_432] {
            let text = Money.format(cents: cents, currencyCode: "CAD", locale: enCA)
            XCTAssertEqual(Money.cents(from: text, locale: enCA), cents, text)
        }
    }
}
