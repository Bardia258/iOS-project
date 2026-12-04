import Foundation
import Observation

/// The app's in-memory view of the store, observed by SwiftUI.
///
/// Views read `receipts` and `budgets` and call the async methods to change
/// them. Each change goes to the store first, then the arrays are reloaded,
/// so the screen always shows what was actually saved. Store errors are put
/// in `errorMessage`, which views show as an alert.
@MainActor
@Observable
public final class ReceiptLibrary {
    public private(set) var receipts: [ReceiptRecord] = []
    public private(set) var budgets: [BudgetRecord] = []
    public private(set) var isLoaded = false
    public var errorMessage: String?

    @ObservationIgnored private let store: any ReceiptStore

    public init(store: any ReceiptStore) {
        self.store = store
    }

    /// For previews: starts with data already loaded, no async load needed.
    public init(store: any ReceiptStore, preloadedReceipts: [ReceiptRecord], budgets: [BudgetRecord]) {
        self.store = store
        self.receipts = preloadedReceipts.sorted { $0.date > $1.date }
        self.budgets = budgets
        self.isLoaded = true
    }

    /// A library seeded with the sample data, for SwiftUI previews.
    public static func preview() -> ReceiptLibrary {
        ReceiptLibrary(store: InMemoryReceiptStore.seeded(),
                       preloadedReceipts: SampleData.receipts, budgets: SampleData.budgets)
    }

    public func receipt(id: UUID) -> ReceiptRecord? {
        receipts.first { $0.id == id }
    }

    // MARK: - Loading

    public func load() async {
        isLoaded = await perform { }
    }

    // MARK: - Receipts

    @discardableResult
    public func add(_ receipt: ReceiptRecord) async -> Bool {
        await perform { try await self.store.save(receipt) }
    }

    @discardableResult
    public func update(_ receipt: ReceiptRecord) async -> Bool {
        await perform { try await self.store.update(receipt) }
    }

    /// Save from a review sheet. A successful write updates the receipt even
    /// if another record later prevents a full library reload.
    func persistReviewed(_ receipt: ReceiptRecord, replacing: Bool = false) async throws {
        if replacing {
            try await store.update(receipt)
        } else {
            try await store.save(receipt)
        }
        receipts.removeAll { $0.id == receipt.id }
        receipts.append(receipt)
        receipts.sort { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
        if !isLoaded { await load() }
    }

    @discardableResult
    public func delete(id: UUID) async -> Bool {
        await perform { try await self.store.deleteReceipt(id: id) }
    }

    // MARK: - Budgets

    @discardableResult
    public func saveBudget(_ budget: BudgetRecord) async -> Bool {
        await perform { try await self.store.save(budget) }
    }

    @discardableResult
    public func deleteBudget(id: UUID) async -> Bool {
        await perform { try await self.store.deleteBudget(id: id) }
    }

    // MARK: - Helpers

    /// Runs a store change, then reloads. Returns false (and sets
    /// `errorMessage`) if anything failed.
    private func perform(_ change: () async throws -> Void) async -> Bool {
        do {
            try await change()
            receipts = try await store.fetchReceipts()
            budgets = try await store.fetchBudgets()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
