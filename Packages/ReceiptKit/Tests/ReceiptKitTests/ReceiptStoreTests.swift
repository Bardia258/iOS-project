import XCTest
@testable import ReceiptKit

final class InMemoryReceiptStoreTests: XCTestCase {

    private func receipt(merchant: String = "Shop", daysAgo: Double = 0) -> ReceiptRecord {
        ReceiptRecord(merchant: merchant, date: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86_400),
                      subtotalCents: 100, taxCents: 0, tipCents: 0, totalCents: 100,
                      category: .other, extractionMethod: .manual)
    }

    func testSeededStoreHasSampleData() async throws {
        let store: any ReceiptStore = InMemoryReceiptStore.seeded()
        let receipts = try await store.fetchReceipts()
        let budgets = try await store.fetchBudgets()
        XCTAssertEqual(receipts.count, 3)
        XCTAssertEqual(budgets.count, 3)
        XCTAssertTrue(budgets.first?.isOverall == true, "overall budget sorts first")
    }

    func testReceiptsSortNewestFirst() async throws {
        let store: any ReceiptStore = InMemoryReceiptStore(receipts: [receipt(merchant: "Old", daysAgo: 5), receipt(merchant: "New")])
        let names = try await store.fetchReceipts().map(\.merchant)
        XCTAssertEqual(names, ["New", "Old"])
    }

    func testSaveUpdateDelete() async throws {
        let store: any ReceiptStore = InMemoryReceiptStore()
        var record = receipt()
        try await store.save(record)

        record.merchant = "Renamed"
        try await store.update(record)
        let afterUpdate = try await store.fetchReceipts()
        XCTAssertEqual(afterUpdate.map(\.merchant), ["Renamed"])

        try await store.deleteReceipt(id: record.id)
        let afterDelete = try await store.fetchReceipts()
        XCTAssertTrue(afterDelete.isEmpty)
    }

    func testErrors() async throws {
        let store: any ReceiptStore = InMemoryReceiptStore()
        let record = receipt()
        try await store.save(record)

        do { try await store.save(record); XCTFail("duplicate save") }
        catch { XCTAssertEqual(error as? ReceiptStoreError, .alreadyExists(record.id)) }

        let missing = receipt()
        do { try await store.update(missing); XCTFail("update missing") }
        catch { XCTAssertEqual(error as? ReceiptStoreError, .notFound(missing.id)) }

        do { try await store.deleteReceipt(id: missing.id); XCTFail("delete missing") }
        catch { XCTAssertEqual(error as? ReceiptStoreError, .notFound(missing.id)) }
    }

    func testBudgetsUpsertAndDelete() async throws {
        let store: any ReceiptStore = InMemoryReceiptStore()
        var budget = BudgetRecord(category: .dining, limitCents: 10_000)
        try await store.save(budget)
        budget.limitCents = 20_000
        try await store.save(budget)
        let budgets = try await store.fetchBudgets()
        XCTAssertEqual(budgets.map(\.limitCents), [20_000])

        try await store.deleteBudget(id: budget.id)
        let afterDelete = try await store.fetchBudgets()
        XCTAssertTrue(afterDelete.isEmpty)
    }
}

/// A store whose every write fails, to test error reporting.
struct FailingStore: ReceiptStore {
    struct Failure: LocalizedError { var errorDescription: String? { "Disk full" } }
    func fetchReceipts() async throws -> [ReceiptRecord] { [] }
    func save(_ receipt: ReceiptRecord) async throws { throw Failure() }
    func update(_ receipt: ReceiptRecord) async throws { throw Failure() }
    func deleteReceipt(id: UUID) async throws { throw Failure() }
    func fetchBudgets() async throws -> [BudgetRecord] { [] }
    func save(_ budget: BudgetRecord) async throws { throw Failure() }
    func deleteBudget(id: UUID) async throws { throw Failure() }
}

final class ReceiptLibraryTests: XCTestCase {

    @MainActor
    func testLoadAddUpdateDelete() async throws {
        let library = ReceiptLibrary(store: InMemoryReceiptStore.seeded())
        XCTAssertFalse(library.isLoaded)
        await library.load()
        XCTAssertTrue(library.isLoaded)
        XCTAssertEqual(library.receipts.count, 3)

        var draft = ReceiptDraft(merchant: "Corner Store", totalCents: 500)
        draft.subtotalCents = 500
        let record = draft.makeRecord()
        let added = await library.add(record)
        XCTAssertTrue(added)
        XCTAssertEqual(library.receipts.count, 4)
        XCTAssertNotNil(library.receipt(id: record.id))

        var edited = record
        edited.merchant = "Corner Shop"
        await library.update(edited)
        XCTAssertEqual(library.receipt(id: record.id)?.merchant, "Corner Shop")

        await library.delete(id: record.id)
        XCTAssertNil(library.receipt(id: record.id))
        XCTAssertNil(library.errorMessage)
    }

    @MainActor
    func testBudgets() async {
        let library = ReceiptLibrary(store: InMemoryReceiptStore())
        await library.saveBudget(BudgetRecord(category: nil, limitCents: 100_000))
        XCTAssertEqual(library.budgets.count, 1)
        await library.deleteBudget(id: library.budgets[0].id)
        XCTAssertTrue(library.budgets.isEmpty)
    }

    @MainActor
    func testStoreErrorsBecomeMessages() async {
        let library = ReceiptLibrary(store: FailingStore())
        let saved = await library.add(ReceiptDraft(merchant: "X").makeRecord())
        XCTAssertFalse(saved)
        XCTAssertEqual(library.errorMessage, "Disk full")
    }

    @MainActor
    func testPreviewLibraryIsPreloaded() {
        let library = ReceiptLibrary.preview()
        XCTAssertTrue(library.isLoaded)
        XCTAssertEqual(library.receipts.count, 3)
    }
}

final class ReceiptFilterTests: XCTestCase {
    private let receipts = SampleData.receipts

    func testEmptyFilterReturnsAllNewestFirst() {
        let result = ReceiptFilter().apply(to: receipts)
        XCTAssertEqual(result.count, 3)
        XCTAssertEqual(result.first?.merchant, "Northshore Coffee Co.")
        XCTAssertFalse(ReceiptFilter().isActive)
    }

    func testSearchesMerchantItemsAndCategory() {
        XCTAssertEqual(ReceiptFilter(searchText: "bistro").apply(to: receipts).map(\.merchant), ["Harbourview Bistro"])
        XCTAssertEqual(ReceiptFilter(searchText: "AVOCADO").apply(to: receipts).map(\.merchant), ["Fresh Valley Market"])
        XCTAssertEqual(ReceiptFilter(searchText: "groceries").apply(to: receipts).count, 1)
        XCTAssertEqual(ReceiptFilter(searchText: "  ").apply(to: receipts).count, 3)
        XCTAssertTrue(ReceiptFilter(searchText: "zzz").apply(to: receipts).isEmpty)
    }

    func testIgnoresAccents() {
        var record = receipts[0]
        record.merchant = "Café Olé"
        XCTAssertEqual(ReceiptFilter(searchText: "cafe").apply(to: [record]).count, 1)
    }

    func testCategoryFilterCombinesWithSearch() {
        XCTAssertEqual(ReceiptFilter(category: .dining).apply(to: receipts).count, 2)
        XCTAssertEqual(ReceiptFilter(searchText: "latte", category: .dining).apply(to: receipts).count, 1)
        XCTAssertTrue(ReceiptFilter(searchText: "latte", category: .groceries).apply(to: receipts).isEmpty)
        XCTAssertTrue(ReceiptFilter(category: .health).isActive)
    }
}
