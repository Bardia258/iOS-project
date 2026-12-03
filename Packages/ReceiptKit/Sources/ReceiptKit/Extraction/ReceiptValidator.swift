import Foundation

/// Something about a receipt's numbers that doesn't add up. These are
/// warnings for the review screen, not errors: the user decides.
public enum ValidationIssue: Hashable, Sendable, Identifiable {
    /// Line items don't sum to the subtotal (an item was missed or misread).
    case itemsDoNotMatchSubtotal(itemsCents: Int64, subtotalCents: Int64)
    /// Subtotal + tax + tip is not the total.
    case totalDoesNotAddUp(expectedCents: Int64, totalCents: Int64)
    /// No total was found.
    case missingTotal

    public var id: String {
        switch self {
        case .itemsDoNotMatchSubtotal: "items"
        case .totalDoesNotAddUp: "total"
        case .missingTotal: "missingTotal"
        }
    }

    public var message: String {
        switch self {
        case let .itemsDoNotMatchSubtotal(items, subtotal):
            "Items add up to \(Money.format(cents: items)), but the subtotal is \(Money.format(cents: subtotal)). Check for a missing or misread item."
        case let .totalDoesNotAddUp(expected, total):
            "Subtotal + tax + tip is \(Money.format(cents: expected)), but the total is \(Money.format(cents: total))."
        case .missingTotal:
            "No total was found. Enter the total from the receipt."
        }
    }
}

/// Checks that a receipt's numbers are consistent, allowing a 1 cent
/// difference for rounding.
public struct ReceiptValidator: Sendable {
    public var toleranceCents: Int64

    public init(toleranceCents: Int64 = 1) {
        self.toleranceCents = toleranceCents
    }

    public func validate(_ draft: ReceiptDraft) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []

        if !draft.lineItems.isEmpty {
            let itemsSum = draft.lineItemsSumCents
            if abs(itemsSum - draft.subtotalCents) > toleranceCents {
                issues.append(.itemsDoNotMatchSubtotal(itemsCents: itemsSum, subtotalCents: draft.subtotalCents))
            }
        }

        if draft.totalCents <= 0 {
            issues.append(.missingTotal)
        } else {
            let expected = draft.subtotalCents + draft.taxCents + draft.tipCents
            if abs(expected - draft.totalCents) > toleranceCents {
                issues.append(.totalDoesNotAddUp(expectedCents: expected, totalCents: draft.totalCents))
            }
        }
        return issues
    }
}
