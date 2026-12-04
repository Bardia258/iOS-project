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
    case amountOutOfRange

    public var id: String {
        switch self {
        case .itemsDoNotMatchSubtotal: "items"
        case .totalDoesNotAddUp: "total"
        case .missingTotal: "missingTotal"
        case .amountOutOfRange: "amountOutOfRange"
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
        case .amountOutOfRange:
            "An amount is too large. Check the prices, quantities and totals before saving."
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
        let itemsSum = draft.lineItemsSumCents
        guard [itemsSum, draft.subtotalCents, draft.taxCents, draft.tipCents, draft.totalCents]
                .allSatisfy(Money.isValidAmount),
              draft.lineItems.allSatisfy({ item in
                  Money.isValidAmount(item.totalCents)
                      && Money.lineTotal(unitPriceCents: item.unitPriceCents, quantity: item.quantity) != nil
              })
        else { return [.amountOutOfRange] }

        let tolerance = max(0, toleranceCents)
        if !draft.lineItems.isEmpty, draft.totalCents > 0,
           !ReceiptCharges.matching(itemsCents: itemsSum, subtotalCents: draft.subtotalCents,
                                    taxCents: draft.taxCents, tipCents: draft.tipCents,
                                    totalCents: draft.totalCents, toleranceCents: tolerance).isEmpty {
            return []
        }

        var issues: [ValidationIssue] = []

        if !draft.lineItems.isEmpty {
            if abs(itemsSum - draft.subtotalCents) > tolerance {
                issues.append(.itemsDoNotMatchSubtotal(itemsCents: itemsSum, subtotalCents: draft.subtotalCents))
            }
        }

        if draft.totalCents <= 0 {
            issues.append(.missingTotal)
        } else {
            let expected = draft.subtotalCents + draft.taxCents + draft.tipCents
            if abs(expected - draft.totalCents) > tolerance {
                issues.append(.totalDoesNotAddUp(expectedCents: expected, totalCents: draft.totalCents))
            }
        }
        return issues
    }
}

/// The tax and tip charged separately from the printed item prices.
struct ReceiptCharges {
    let tax: Int64
    let tip: Int64

    static func matching(itemsCents: Int64, subtotalCents: Int64, taxCents: Int64,
                         tipCents: Int64, totalCents: Int64, toleranceCents: Int64 = 0) -> [Self] {
        guard taxCents >= 0, tipCents >= 0 else { return [] }
        let taxOptions: [Int64] = taxCents == 0 ? [0] : [0, taxCents]
        let tipOptions: [Int64] = tipCents == 0 ? [0] : [0, tipCents]
        return taxOptions.flatMap { tax in
            tipOptions.compactMap { tip in
                guard abs(itemsCents + tax + tip - totalCents) <= toleranceCents else { return nil }
                let included = (taxCents - tax) + (tipCents - tip)
                guard included <= itemsCents,
                      abs(subtotalCents - itemsCents) <= toleranceCents
                        || abs(subtotalCents - (itemsCents - included)) <= toleranceCents
                else { return nil }
                return Self(tax: tax, tip: tip)
            }
        }
    }
}
