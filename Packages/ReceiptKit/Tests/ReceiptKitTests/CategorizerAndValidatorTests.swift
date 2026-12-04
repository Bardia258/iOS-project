import XCTest
@testable import ReceiptKit

final class KeywordCategorizerTests: XCTestCase {
    private let categorizer = KeywordCategorizer()

    func testSampleReceipts() throws {
        for record in SampleData.receipts {
            XCTAssertEqual(categorizer.categorize(ReceiptDraft(record: record)), record.category, record.merchant)
        }
    }

    func testMerchantKeywords() {
        XCTAssertEqual(categorizer.categorize(merchant: "Petro-Canada #123", itemNames: []), .transport)
        XCTAssertEqual(categorizer.categorize(merchant: "London Drugs", itemNames: []), .health)
        XCTAssertEqual(categorizer.categorize(merchant: "BC Hydro", itemNames: []), .utilities)
        XCTAssertEqual(categorizer.categorize(merchant: "Cineplex Odeon", itemNames: []), .entertainment)
        XCTAssertEqual(categorizer.categorize(merchant: "Best Buy", itemNames: []), .shopping)
    }

    func testItemsDecideWhenMerchantIsUnknown() {
        XCTAssertEqual(categorizer.categorize(merchant: "J&K Ltd", itemNames: ["Milk", "Bread", "Eggs"]), .groceries)
        XCTAssertEqual(categorizer.categorize(merchant: "J&K Ltd", itemNames: ["Unleaded", "Car wash"]), .transport)
    }

    func testMerchantOutweighsItems() {
        // A bakery selling bread is dining, even though bread is a grocery word.
        XCTAssertEqual(categorizer.categorize(merchant: "Sunrise Bakery", itemNames: ["Bread"]), .dining)
    }

    func testMatchesWholeWordsOnly() {
        XCTAssertEqual(categorizer.categorize(merchant: "Barbell Fitness", itemNames: []), .other)
    }

    func testUnknownIsOther() {
        XCTAssertEqual(categorizer.categorize(merchant: "", itemNames: []), .other)
        XCTAssertEqual(categorizer.categorize(merchant: "Acme Widgets Inc", itemNames: ["Widget"]), .other)
    }
}

final class ReceiptValidatorTests: XCTestCase {
    private let validator = ReceiptValidator()

    private func draft(items: [Int64], subtotal: Int64, tax: Int64 = 0, tip: Int64 = 0, total: Int64) -> ReceiptDraft {
        ReceiptDraft(
            lineItems: items.map { LineItemDraft(name: "Item", unitPriceCents: $0, totalCents: $0) },
            subtotalCents: subtotal, taxCents: tax, tipCents: tip, totalCents: total
        )
    }

    func testConsistentReceiptHasNoIssues() {
        XCTAssertEqual(validator.validate(draft(items: [500, 250], subtotal: 750, tax: 38, tip: 100, total: 888)), [])
    }

    func testAllowsOneCentRounding() {
        XCTAssertEqual(validator.validate(draft(items: [333, 333, 333], subtotal: 1000, total: 1001)), [])
    }

    func testAcceptsIncludedTaxWithPrintedSubtotalBeforeOrAfterTax() {
        for subtotal in [1_000, 1_200] as [Int64] {
            let receipt = draft(items: [1_200], subtotal: subtotal, tax: 200, total: 1_200)
            XCTAssertEqual(validator.validate(receipt), [])
            XCTAssertEqual(try SplitCalculator(receipt: receipt.makeRecord()).taxCents, 0)
        }
    }

    func testOversizedLineAmountsAreRejectedWithoutOverflowing() {
        let receipt = draft(items: [Int64.max, Int64.max], subtotal: 0, total: 1)
        XCTAssertEqual(validator.validate(receipt), [.amountOutOfRange])
    }

    func testFlagsItemsNotMatchingSubtotal() {
        let issues = validator.validate(draft(items: [500], subtotal: 750, total: 750))
        XCTAssertEqual(issues, [.itemsDoNotMatchSubtotal(itemsCents: 500, subtotalCents: 750)])
    }

    func testFlagsTotalThatDoesNotAddUp() {
        let issues = validator.validate(draft(items: [1000], subtotal: 1000, tax: 50, total: 1100))
        XCTAssertEqual(issues, [.totalDoesNotAddUp(expectedCents: 1050, totalCents: 1100)])
    }

    func testFlagsMissingTotal() {
        XCTAssertEqual(validator.validate(draft(items: [], subtotal: 0, total: 0)), [.missingTotal])
    }

    func testSkipsItemCheckWithNoItems() {
        XCTAssertEqual(validator.validate(draft(items: [], subtotal: 900, tax: 45, total: 945)), [])
    }

    func testMessagesMentionAmounts() {
        let message = ValidationIssue.itemsDoNotMatchSubtotal(itemsCents: 500, subtotalCents: 750).message
        XCTAssertTrue(message.contains("5.00") && message.contains("7.50"), message)
    }
}
