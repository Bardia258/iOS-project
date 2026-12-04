import ReceiptPersistence
import XCTest
@testable import ReceiptKit

final class CoreDataReceiptStoreTests: XCTestCase {
    @MainActor
    func testReceiptBudgetAndSplitSurviveReopeningAndDeleteIndependently() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")
        var receipt = try XCTUnwrap(SampleData.restaurant)
        receipt.imageData = Data([1, 2, 3])
        let budget = BudgetRecord(category: .dining, limitCents: 12_000)
        let bill = try makeBill(for: receipt)

        do {
            let store = CoreDataReceiptStore(storeURL: url)
            try await store.save(receipt)
            try await store.save(budget)
            try await store.saveSplit(bill, for: receipt)
            do {
                try await store.saveSplit(bill, for: receipt)
                XCTFail("A retry inserted a duplicate split ID.")
            } catch {
                XCTAssertEqual(error as? ReceiptStoreError, .alreadyExists(bill.id))
            }
        }

        let reopened = CoreDataReceiptStore(storeURL: url)
        let savedReceipts = try await reopened.fetchReceipts()
        let savedBudgets = try await reopened.fetchBudgets()
        let savedSplits = try await reopened.fetchSplits()
        XCTAssertEqual(savedReceipts, [receipt])
        XCTAssertEqual(savedBudgets, [budget])
        XCTAssertEqual(savedSplits, [bill])
        XCTAssertEqual(savedReceipts.reduce(0) { $0 + $1.totalCents }, receipt.totalCents)

        try await reopened.deleteReceipt(id: receipt.id)
        let deletedReceipts = try await reopened.fetchReceipts()
        let preservedSplits = try await reopened.fetchSplits()
        XCTAssertTrue(deletedReceipts.isEmpty)
        XCTAssertEqual(preservedSplits, [bill])
        try await reopened.deleteSplit(id: bill.id)
        try await reopened.deleteBudget(id: budget.id)
        let deletedSplits = try await reopened.fetchSplits()
        let deletedBudgets = try await reopened.fetchBudgets()
        XCTAssertTrue(deletedSplits.isEmpty)
        XCTAssertTrue(deletedBudgets.isEmpty)
    }

    @MainActor
    func testEditedReceiptRejectsStaleSplit() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = CoreDataReceiptStore(storeURL: directory.appendingPathComponent("test.sqlite"))
        let receipt = try XCTUnwrap(SampleData.restaurant)
        let bill = try makeBill(for: receipt)
        try await store.save(receipt)
        var edited = receipt
        edited.merchant = "Corrected restaurant"
        try await store.update(edited)

        do {
            try await store.saveSplit(bill, for: receipt)
            XCTFail("The stale split was accepted.")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("receipt has changed"))
        }
        let splits = try await store.fetchSplits()
        XCTAssertTrue(splits.isEmpty)
    }

    @MainActor
    func testFailedStoreOpenDoesNotReportSuccessfulReceiptSave() async throws {
        let blocker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data([0]).write(to: blocker)
        defer { try? FileManager.default.removeItem(at: blocker) }
        let store = CoreDataReceiptStore(storeURL: blocker.appendingPathComponent("test.sqlite"))
        let library = ReceiptLibrary(store: store)
        let receipt = try XCTUnwrap(SampleData.restaurant)
        do {
            try await library.persistReviewed(receipt)
            XCTFail("The store opened beneath a regular file.")
        } catch {
            XCTAssertTrue(library.receipts.isEmpty)
        }
    }

    private func makeBill(for receipt: ReceiptRecord) throws -> SplitBillRecord {
        let calculator = try SplitCalculator(receipt: receipt)
        let person = SplitParticipant(name: "You")
        let assignments = Dictionary(uniqueKeysWithValues: calculator.units.map { ($0.id, Set([person.id])) })
        let totals = try calculator.calculate(participants: [person], assignments: assignments, extraTip: .amount(0))
        return SplitBillRecord(id: UUID(), receipt: receipt, currencyCode: "CAD",
                               units: calculator.units, assignments: assignments, totals: totals)
    }
}
