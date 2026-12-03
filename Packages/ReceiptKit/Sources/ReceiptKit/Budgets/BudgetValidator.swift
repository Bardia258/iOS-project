import Foundation

public enum BudgetValidationError: Equatable, Sendable {
    case limitMustBePositive
    /// There is already a budget for this category (`nil` = overall).
    case duplicate(ReceiptCategory?)

    public var message: String {
        switch self {
        case .limitMustBePositive:
            "Enter a limit greater than $0."
        case .duplicate(let category):
            "There's already \(category.map { "a \($0.displayName)" } ?? "an overall") budget. Edit that one instead."
        }
    }
}

/// Rules for adding or editing a budget.
public enum BudgetValidator {
    /// - Parameter editingID: the budget being edited, so it doesn't count as
    ///   a duplicate of itself.
    public static func validate(limitCents: Int64, category: ReceiptCategory?,
                                editingID: UUID?, existing: [BudgetRecord]) -> BudgetValidationError? {
        guard limitCents > 0 else { return .limitMustBePositive }
        if existing.contains(where: { $0.category == category && $0.id != editingID }) {
            return .duplicate(category)
        }
        return nil
    }
}
