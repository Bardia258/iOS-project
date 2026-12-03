import Foundation

struct SplitCalculator {
    static let maxParticipants = 12
    private static let maxUnits = 200
    private static let maxCents: Int64 = 100_000_000
    // Divisible by every group size from 1 through 12. Keep shared fractions
    // exact until the final allocation of cents.
    private static let sharesPerCent: Int64 = 27_720

    let units: [SplitUnit]
    let itemTotalCents: Int64
    let taxCents: Int64
    let receiptTipCents: Int64
    let hasPrintedTip: Bool
    private let tipBaseCents: Int64

    init(receipt: ReceiptRecord) throws {
        guard !receipt.lineItems.isEmpty else { throw SplitError.noItems }
        guard receipt.lineItems.count <= Self.maxUnits,
              [receipt.subtotalCents, receipt.taxCents, receipt.tipCents, receipt.totalCents]
                .allSatisfy({ (0...Self.maxCents).contains($0) }),
              Set(receipt.lineItems.map(\.id)).count == receipt.lineItems.count
        else { throw SplitError.invalidReceipt }

        var units: [SplitUnit] = []
        var total: Int64 = 0
        for (index, item) in receipt.sortedLineItems.enumerated() {
            guard item.quantity > 0, item.quantity <= Self.maxUnits - units.count,
                  (0...Self.maxCents).contains(item.totalCents),
                  (0...Self.maxCents).contains(item.unitPriceCents),
                  !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw SplitError.invalidReceipt }
            total += item.totalCents
            let (base, remainder) = item.totalCents.quotientAndRemainder(dividingBy: Int64(item.quantity))
            for unitIndex in 0..<item.quantity {
                units.append(SplitUnit(
                    id: .init(lineID: item.id, unitIndex: unitIndex), name: item.name,
                    lineNumber: index + 1, quantity: item.quantity,
                    cents: base + (Int64(unitIndex) < remainder ? 1 : 0)
                ))
            }
        }
        guard (1...Self.maxCents).contains(total) else { throw SplitError.noItems }

        // A printed tax or gratuity can already be included in the item prices.
        // Accept only an exact, unambiguous match with the printed total.
        let taxOptions = receipt.taxCents == 0 ? [0] : [0, receipt.taxCents]
        let tipOptions = receipt.tipCents == 0 ? [0] : [0, receipt.tipCents]
        let matches = taxOptions.flatMap { tax in
            tipOptions.compactMap { tip -> (tax: Int64, tip: Int64)? in
                guard total + tax + tip == receipt.totalCents else { return nil }
                let embedded = receipt.taxCents - tax + receipt.tipCents - tip
                guard receipt.subtotalCents == total || receipt.subtotalCents == total - embedded
                else { return nil }
                return (tax, tip)
            }
        }
        guard matches.count == 1, let charges = matches.first else { throw SplitError.totalsMismatch }
        let embedded = receipt.taxCents - charges.tax + receipt.tipCents - charges.tip
        guard embedded <= total else { throw SplitError.totalsMismatch }
        self.units = units
        self.itemTotalCents = total
        self.taxCents = charges.tax
        self.receiptTipCents = charges.tip
        self.hasPrintedTip = receipt.tipCents > 0
        self.tipBaseCents = total - embedded
    }

    static func validParticipants(_ participants: [SplitParticipant]) -> Bool {
        let names = participants.map { $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) }
        return (1...maxParticipants).contains(participants.count)
            && names.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 40 }
            && Set(names).count == participants.count
            && Set(participants.map(\.id)).count == participants.count
    }

    static func tipAmount(from text: String, locale: Locale = .current) throws -> Int64 {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if input.isEmpty { return 0 }
        let separator = locale.decimalSeparator ?? "."
        let parts = input.components(separatedBy: separator)
        guard input.count <= 12, parts.count <= 2,
              input.unicodeScalars.contains(where: { (48...57).contains($0.value) }),
              parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
              parts.count == 1 || parts[1].count <= 2,
              let amount = Decimal(string: parts.joined(separator: "."), locale: Locale(identifier: "en_US_POSIX")),
              let cents = Money.cents(from: amount), (0...maxCents).contains(cents)
        else { throw SplitError.invalidTip }
        return cents
    }

    func calculate(
        participants: [SplitParticipant], assignments: SplitAssignments, extraTip: SplitTip
    ) throws -> SplitTotals {
        guard Self.validParticipants(participants) else { throw SplitError.invalidParticipants }
        let people = Set(participants.map(\.id))
        guard Set(assignments.keys).isSubset(of: Set(units.map(\.id))),
              assignments.values.allSatisfy({ $0.isSubset(of: people) })
        else { throw SplitError.invalidAssignments }

        var weights: [UUID: Int64] = [:]
        for unit in units {
            guard let group = assignments[unit.id], !group.isEmpty else { throw SplitError.unassignedItems }
            let share = unit.cents * (Self.sharesPerCent / Int64(group.count))
            for person in group { weights[person, default: 0] += share }
        }

        let tip: Int64
        switch extraTip {
        case .percent(let percent):
            guard (0...100).contains(percent),
                  let cents = Money.cents(from: Money.decimal(fromCents: tipBaseCents) * Decimal(percent) / 100)
            else { throw SplitError.invalidTip }
            tip = cents
        case .amount(let cents):
            tip = cents
        }
        guard (0...Self.maxCents).contains(tip) else { throw SplitError.invalidTip }

        let orderedWeights = participants.map { weights[$0.id, default: 0] }
        var roundingErrors = Array(repeating: Int64(0), count: participants.count)
        let subtotals = Self.allocate(itemTotalCents, weights: orderedWeights, roundingErrors: &roundingErrors)
        let taxes = Self.allocate(taxCents, weights: orderedWeights, roundingErrors: &roundingErrors)
        let receiptTips = Self.allocate(receiptTipCents, weights: orderedWeights, roundingErrors: &roundingErrors)
        let extraTips = Self.allocate(tip, weights: orderedWeights, roundingErrors: &roundingErrors)
        let charges = participants.indices.map { index in
            SplitCharge(participant: participants[index], subtotalCents: subtotals[index],
                        taxCents: taxes[index], receiptTipCents: receiptTips[index], extraTipCents: extraTips[index])
        }
        return SplitTotals(charges: charges, subtotalCents: itemTotalCents, taxCents: taxCents,
                           receiptTipCents: receiptTipCents, extraTipCents: tip)
    }

    private static func allocate(_ cents: Int64, weights: [Int64], roundingErrors: inout [Int64]) -> [Int64] {
        let totalWeight = weights.reduce(0, +)
        let parts = weights.map { weight in
            totalWeight.dividingFullWidth(cents.multipliedFullWidth(by: weight))
        }
        var amounts = parts.map(\.quotient)
        // The largest fractions get the leftover cents. Break ties by who
        // lost cents in earlier components, then by participant order.
        let remainderOrder = parts.indices.sorted { lhs, rhs in
            if parts[lhs].remainder != parts[rhs].remainder {
                return parts[lhs].remainder > parts[rhs].remainder
            }
            if roundingErrors[lhs] != roundingErrors[rhs] {
                return roundingErrors[lhs] < roundingErrors[rhs]
            }
            return lhs < rhs
        }
        let remainderCount = Int(cents - amounts.reduce(0, +))
        for index in parts.indices { roundingErrors[index] -= parts[index].remainder }
        for index in remainderOrder.prefix(remainderCount) {
            amounts[index] += 1
            roundingErrors[index] += totalWeight
        }
        return amounts
    }
}
