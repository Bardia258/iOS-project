import Foundation

/// Budget period. Only monthly for now; an enum keeps room to add more.
public enum BudgetPeriod: String, CaseIterable, Codable, Sendable {
    case monthly
}

/// A spending limit. Mirrors the partner's Core Data `Budget` entity.
public struct BudgetRecord: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    /// The category this budget limits, or `nil` for the overall monthly budget.
    public var category: ReceiptCategory?
    public var limitCents: Int64
    public var period: BudgetPeriod
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        category: ReceiptCategory?,
        limitCents: Int64,
        period: BudgetPeriod = .monthly,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.category = category
        self.limitCents = limitCents
        self.period = period
        self.createdAt = createdAt
    }

    /// True for the overall (all categories) budget.
    public var isOverall: Bool { category == nil }
}
