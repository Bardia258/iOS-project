import XCTest
@testable import ReceiptKit

final class BasicReceiptParserTests: XCTestCase {

    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        // The fixtures' dates are written with a fixed -08:00 offset. A fixed
        // offset (not "America/Vancouver") keeps the test independent of the
        // machine's time zone database and daylight-saving rules.
        calendar.timeZone = TimeZone(secondsFromGMT: -8 * 3600)!
        return calendar
    }()

    private var parser: BasicReceiptParser {
        BasicReceiptParser(dateParser: ReceiptDateParser(calendar: calendar))
    }

    private let fallback = Date(timeIntervalSince1970: 0)

    // MARK: - The three sample receipts

    /// Every amount, quantity and the date must match the hand-checked fixture.
    private func assertParsesLikeFixture(_ record: ReceiptRecord?, merchant: String,
                                         file: StaticString = #filePath, line: UInt = #line) throws {
        let record = try XCTUnwrap(record, file: file, line: line)
        let draft = parser.parse(record.rawText, fallbackDate: fallback)

        XCTAssertEqual(draft.merchant, merchant, file: file, line: line)
        XCTAssertEqual(draft.date, record.date, file: file, line: line)
        XCTAssertEqual(draft.subtotalCents, record.subtotalCents, "subtotal", file: file, line: line)
        XCTAssertEqual(draft.taxCents, record.taxCents, "tax", file: file, line: line)
        XCTAssertEqual(draft.tipCents, record.tipCents, "tip", file: file, line: line)
        XCTAssertEqual(draft.totalCents, record.totalCents, "total", file: file, line: line)
        XCTAssertEqual(draft.extractionMethod, .basic, file: file, line: line)

        let expected = record.sortedLineItems
        XCTAssertEqual(draft.lineItems.count, expected.count, "item count", file: file, line: line)
        for (parsed, fixture) in zip(draft.lineItems, expected) {
            XCTAssertEqual(parsed.quantity, fixture.quantity, fixture.name, file: file, line: line)
            XCTAssertEqual(parsed.unitPriceCents, fixture.unitPriceCents, fixture.name, file: file, line: line)
            XCTAssertEqual(parsed.totalCents, fixture.totalCents, fixture.name, file: file, line: line)
        }
        XCTAssertEqual(ReceiptValidator().validate(draft), [], file: file, line: line)
    }

    func testParsesGroceryReceipt() throws {
        try assertParsesLikeFixture(SampleData.grocery, merchant: "Fresh Valley Market")
        let draft = parser.parse(try XCTUnwrap(SampleData.grocery).rawText)
        XCTAssertEqual(draft.lineItems.map(\.name),
                       ["Bananas", "2% Milk 4L", "Ww Bread", "Avocado", "Eggs Free Range 12", "Sparkling Wtr 12PK"])
    }

    func testParsesRestaurantReceiptWithTaxAndTip() throws {
        try assertParsesLikeFixture(SampleData.restaurant, merchant: "Harbourview Bistro")
    }

    func testParsesCoffeeReceipt() throws {
        try assertParsesLikeFixture(SampleData.coffee, merchant: "Northshore Coffee Co.")
    }

    // MARK: - Variations seen on real receipts

    func testSummaryKeywordVariants() {
        let draft = parser.parse("""
        CORNER STORE
        CHIPS 2.50
        SODA 1.75 T
        Sub-Total $4.25
        HST 13% 0.55
        Amount Due $4.80
        CHANGE DUE 0.20
        """)
        XCTAssertEqual(draft.lineItems.map(\.totalCents), [250, 175])
        XCTAssertEqual(draft.subtotalCents, 425)
        XCTAssertEqual(draft.taxCents, 55)
        XCTAssertEqual(draft.totalCents, 480)
    }

    func testIgnoresPaymentLinesAfterTotal() {
        let draft = parser.parse("""
        SHOP
        ITEM ONE 10.00
        TOTAL 10.00
        VISA 10.00
        CASH 20.00
        """)
        XCTAssertEqual(draft.lineItems.count, 1)
        XCTAssertEqual(draft.totalCents, 1000)
    }

    func testPaymentBalanceDoesNotOverwritePurchaseTotal() {
        let draft = parser.parse("""
        SHOP
        ITEM ONE 10.00
        TOTAL 10.00
        VISA 5.00
        BALANCE DUE 5.00
        VISA 5.00
        AMOUNT DUE 0.00
        """)
        XCTAssertEqual(draft.totalCents, 1000)
    }

    func testUnpaidBalanceCanSupplyAMissingTotal() {
        let draft = parser.parse("PARKING LOT\nBALANCE DUE 5.25")
        XCTAssertEqual(draft.totalCents, 525)
    }

    func testTipPrintedAfterFirstTotalUsesFinalTotal() {
        let draft = parser.parse("""
        DINER
        PANCAKES 12.00
        SUBTOTAL 12.00
        GST 0.60
        TOTAL 12.60
        TIP 2.00
        TOTAL 14.60
        """)
        XCTAssertEqual(draft.tipCents, 200)
        XCTAssertEqual(draft.totalCents, 1460)
        XCTAssertEqual(ReceiptValidator().validate(draft), [])
    }

    func testTotalTaxLineIsNotDoubleCounted() {
        let draft = parser.parse("""
        STORE
        THING 10.00
        GST 0.50
        PST 0.70
        TOTAL TAX 1.20
        TOTAL 11.20
        """)
        XCTAssertEqual(draft.taxCents, 120)
    }

    func testQuantityFormats() {
        let draft = parser.parse("""
        BAKERY
        3 x BAGEL 4.50
        2x COOKIE 3.00
        4 @ 0.25
        CANDY 1.00
        TOTAL 8.50
        """)
        XCTAssertEqual(draft.lineItems.map(\.name), ["Bagel", "Cookie", "Candy"])
        XCTAssertEqual(draft.lineItems.map(\.quantity), [3, 2, 4])
        XCTAssertEqual(draft.lineItems.map(\.unitPriceCents), [150, 150, 25])
    }

    /// Vision on iOS 27 read "2 @ 1.99" as "2 a 1.99" on the grocery image.
    func testAtSignMisreadAsLetterA() {
        let draft = parser.parse("""
        MARKET
        2 a 1.99
        AVOCADO 3.98
        A BAGEL 1.25
        TOTAL 5.23
        """)
        XCTAssertEqual(draft.lineItems.map(\.name), ["Avocado", "A Bagel"])
        XCTAssertEqual(draft.lineItems.map(\.quantity), [2, 1])
        XCTAssertEqual(draft.lineItems.map(\.totalCents), [398, 125])
    }

    func testDiscountLinesAreNegativeItems() {
        let draft = parser.parse("""
        MARKET
        CHEESE 8.00
        COUPON 1.00-
        SUBTOTAL 7.00
        TOTAL 7.00
        """)
        XCTAssertEqual(draft.lineItems.map(\.totalCents), [800, -100])
        XCTAssertEqual(ReceiptValidator().validate(draft), [])
    }

    func testItemNamesContainingKeywordsStayItems() {
        let draft = parser.parse("""
        PHARMACY
        Q-TIPS 3.99
        TAXI SNACKS PACK 2.00
        TOTAL 5.99
        """)
        XCTAssertEqual(draft.lineItems.count, 2)
        XCTAssertEqual(draft.tipCents, 0)
        XCTAssertEqual(draft.taxCents, 0)
    }

    func testFillsInMissingSubtotalAndTotal() {
        let noSubtotal = parser.parse("SHOP\nA 1.00\nB 2.00\nTAX 0.15\nTOTAL 3.15")
        XCTAssertEqual(noSubtotal.subtotalCents, 300)

        let noTotal = parser.parse("SHOP\nA 1.00\nB 2.00\nTAX 0.15")
        XCTAssertEqual(noTotal.totalCents, 315)

        let totalOnly = parser.parse("PARKING LOT\nGST 0.25\nTOTAL 5.25")
        XCTAssertEqual(totalOnly.subtotalCents, 500)
    }

    func testMerchantSkipsAddressPhoneAndBanners() {
        let draft = parser.parse("""
        *** RECEIPT ***
        Tel 604-555-0100
        Welcome to Pacific Pizza
        123 Fake St
        SLICE 4.00
        """)
        XCTAssertEqual(draft.merchant, "Pacific Pizza")
    }

    func testMixedCaseMerchantIsKept() {
        XCTAssertEqual(parser.parse("McDonald's\nFRIES 3.00").merchant, "McDonald's")
    }

    func testEmptyTextGivesEmptyDraft() {
        let draft = parser.parse("", fallbackDate: fallback)
        XCTAssertEqual(draft.merchant, "")
        XCTAssertEqual(draft.lineItems, [])
        XCTAssertEqual(draft.totalCents, 0)
        XCTAssertEqual(draft.date, fallback)
        XCTAssertEqual(ReceiptValidator().validate(draft), [.missingTotal])
    }

    // MARK: - Price tokens

    func testPriceTokenRecognition() {
        for token in ["3.98", "$1,234.56", "-1.00", "1.00-", "(2.50)", "12,99", "0.00", "-$3.00"] {
            XCTAssertTrue(ReceiptLine.isPrice(token), token)
        }
        for token in ["12", "604-555-0142", "17:42", "2%", "1.5", "12.345", "$", "abc", ".99", "11/14/2026"] {
            XCTAssertFalse(ReceiptLine.isPrice(token), token)
        }
    }
}
