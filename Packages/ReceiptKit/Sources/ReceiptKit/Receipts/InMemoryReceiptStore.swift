import Foundation

/// A `ReceiptStore` that keeps everything in memory. Used for previews, tests
/// and the demo until the Core Data store exists. An `actor`, so concurrent
/// calls can't corrupt its dictionaries.
public actor InMemoryReceiptStore: ReceiptStore {
    private var receipts: [UUID: ReceiptRecord]
    private var budgets: [UUID: BudgetRecord]

    public init(receipts: [ReceiptRecord] = [], budgets: [BudgetRecord] = []) {
        self.receipts = Dictionary(receipts.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        self.budgets = Dictionary(budgets.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    /// Seeded with the sample receipts and budgets.
    public static func seeded() -> InMemoryReceiptStore {
        InMemoryReceiptStore(receipts: SampleData.receipts, budgets: SampleData.budgets)
    }

    public func fetchReceipts() -> [ReceiptRecord] {
        receipts.values.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    public func save(_ receipt: ReceiptRecord) throws {
        guard receipts[receipt.id] == nil else { throw ReceiptStoreError.alreadyExists(receipt.id) }
        receipts[receipt.id] = receipt
    }

    public func update(_ receipt: ReceiptRecord) throws {
        guard receipts[receipt.id] != nil else { throw ReceiptStoreError.notFound(receipt.id) }
        receipts[receipt.id] = receipt
    }

    public func deleteReceipt(id: UUID) throws {
        guard receipts.removeValue(forKey: id) != nil else { throw ReceiptStoreError.notFound(id) }
    }

    public func fetchBudgets() -> [BudgetRecord] {
        // Overall budget first, then categories in their usual order.
        budgets.values.sorted { lhs, rhs in
            let order = ReceiptCategory.allCases
            let l = lhs.category.flatMap { order.firstIndex(of: $0) } ?? -1
            let r = rhs.category.flatMap { order.firstIndex(of: $0) } ?? -1
            return l < r
        }
    }

    public func save(_ budget: BudgetRecord) {
        budgets[budget.id] = budget
    }

    public func deleteBudget(id: UUID) throws {
        guard budgets.removeValue(forKey: id) != nil else { throw ReceiptStoreError.notFound(id) }
    }
}
