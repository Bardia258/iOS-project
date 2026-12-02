import XCTest
@testable import ReceiptKit

final class ModelTests: XCTestCase {

    func testCategoryHasEightCasesWithNamesAndSymbols() {
        XCTAssertEqual(ReceiptCategory.allCases.count, 8)
        for category in ReceiptCategory.allCases {
            XCTAssertFalse(category.displayName.isEmpty)
            XCTAssertFalse(category.systemImage.isEmpty)
        }
        // Raw values are what Core Data stores; they must not change.
        XCTAssertEqual(ReceiptCategory(rawValue: "groceries"), .groceries)
        XCTAssertEqual(ReceiptCategory(rawValue: "utilities"), .utilities)
    }

    func testDraftRoundTripPreservesRecord() throws {
        let record = try XCTUnwrap(SampleData.restaurant)
        let draft = ReceiptDraft(record: record)
        XCTAssertEqual(draft.makeRecord(), record)
    }

    func testDraftUsesArrayOrderForSortIndex() throws {
        var draft = ReceiptDraft(record: try XCTUnwrap(SampleData.grocery))
        draft.lineItems.reverse()
        let saved = draft.makeRecord()
        XCTAssertEqual(saved.sortedLineItems.map(\.id), draft.lineItems.map(\.id))
        XCTAssertEqual(saved.sortedLineItems.map(\.sortIndex), Array(0..<draft.lineItems.count))
    }

    func testNewDraftGetsFreshIDAndCreatedAt() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var draft = ReceiptDraft()
        draft.merchant = "  Corner Store  "
        draft.lineItems = [LineItemDraft(name: "Gum", unitPriceCents: 199, totalCents: 199)]
        let record = draft.makeRecord(now: now)
        XCTAssertEqual(record.createdAt, now)
        XCTAssertEqual(record.merchant, "Corner Store")
        XCTAssertEqual(record.extractionMethod, .manual)
        XCTAssertEqual(draft.lineItemsSumCents, 199)
    }

    func testOverallBudgetHasNoCategory() {
        XCTAssertTrue(BudgetRecord(category: nil, limitCents: 1000).isOverall)
        XCTAssertFalse(BudgetRecord(category: .health, limitCents: 1000).isOverall)
        XCTAssertEqual(SampleData.budgets.filter(\.isOverall).count, 1)
    }

    func testRouteIsHashable() {
        let id = UUID()
        let routes: Set<Route> = [.receiptDetail(id), .splitter(id), .budgets, .budgets]
        XCTAssertEqual(routes.count, 3)
    }
}
