import XCTest
@testable import ReceiptKit

/// The sample receipts are fixtures for later parser and dashboard tests, so
/// their numbers must be internally consistent.
final class SampleDataTests: XCTestCase {

    func testLoadsThreeSampleReceipts() throws {
        let receipts = try SampleData.loadReceipts()
        XCTAssertEqual(receipts.count, 3)
        XCTAssertEqual(SampleData.receipts.count, 3)
        XCTAssertNotNil(SampleData.grocery)
        XCTAssertNotNil(SampleData.restaurant)
        XCTAssertNotNil(SampleData.coffee)
    }

    func testLineItemsSumToSubtotal() throws {
        for receipt in try SampleData.loadReceipts() {
            let sum = receipt.lineItems.reduce(Int64(0)) { $0 + $1.totalCents }
            XCTAssertEqual(sum, receipt.subtotalCents, receipt.merchant)
        }
    }

    func testSubtotalPlusTaxAndTipEqualsTotal() throws {
        for receipt in try SampleData.loadReceipts() {
            XCTAssertEqual(receipt.subtotalCents + receipt.taxCents + receipt.tipCents,
                           receipt.totalCents, receipt.merchant)
        }
    }

    func testLineTotalsMatchQuantityTimesUnitPrice() throws {
        for receipt in try SampleData.loadReceipts() {
            for item in receipt.lineItems {
                XCTAssertEqual(Int64(item.quantity) * item.unitPriceCents, item.totalCents, item.name)
            }
        }
    }

    func testRestaurantHasTaxAndTip() throws {
        let bistro = try XCTUnwrap(SampleData.restaurant)
        XCTAssertGreaterThan(bistro.taxCents, 0)
        XCTAssertGreaterThan(bistro.tipCents, 0)
        XCTAssertEqual(bistro.category, .dining)
    }

    func testRawTextContainsTheTotal() throws {
        for receipt in try SampleData.loadReceipts() {
            let total = Money.format(cents: receipt.totalCents, currencyCode: "USD",
                                     locale: Locale(identifier: "en_US"))
                .replacingOccurrences(of: "$", with: "")
            XCTAssertTrue(receipt.rawText.contains("TOTAL \(total)"), receipt.merchant)
        }
    }
}
