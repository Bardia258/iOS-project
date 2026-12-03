import Foundation

/// Persistence for receipts and budgets, over plain Swift structs.
///
/// ReceiptKit never touches Core Data directly. Until integration it uses
/// `InMemoryReceiptStore`; at integration the app target adds a
/// `CoreDataReceiptStore` that maps the partner's Receipt, LineItem and
/// Budget entities to these structs. Methods are `async` so that store can do
/// its work on a background context.
public protocol ReceiptStore: Sendable {
    /// All receipts, newest purchase date first.
    func fetchReceipts() async throws -> [ReceiptRecord]
    /// Inserts a new receipt. Throws `alreadyExists` if the ID is taken.
    func save(_ receipt: ReceiptRecord) async throws
    /// Replaces an existing receipt. Throws `notFound` if it doesn't exist.
    func update(_ receipt: ReceiptRecord) async throws
    func deleteReceipt(id: UUID) async throws

    func fetchBudgets() async throws -> [BudgetRecord]
    /// Inserts or replaces a budget.
    func save(_ budget: BudgetRecord) async throws
    func deleteBudget(id: UUID) async throws
}

public enum ReceiptStoreError: Error, Equatable, LocalizedError {
    case notFound(UUID)
    case alreadyExists(UUID)

    public var errorDescription: String? {
        switch self {
        case .notFound: "That item no longer exists."
        case .alreadyExists: "That item has already been saved."
        }
    }
}
