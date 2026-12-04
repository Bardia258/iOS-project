import Foundation

/// Turns the model's output into a `ReceiptDraft`, doing all arithmetic in
/// Swift with exact cents rather than trusting the model to calculate.
public struct ModelOutputConverter: Sendable {
    public var dateParser: ReceiptDateParser

    public init(dateParser: ReceiptDateParser = ReceiptDateParser()) {
        self.dateParser = dateParser
    }

    /// - Throws: `AIExtractionError.emptyResult` if the model found neither
    ///   items nor a total, so the caller falls back to the basic parser.
    public func draft(from output: ModelReceiptOutput, rawText: String, now: Date) throws -> ReceiptDraft {
        let items = try output.items.compactMap(Self.lineItem)
        let total = try Self.cents(output.total)
        guard !items.isEmpty || total > 0 else { throw AIExtractionError.emptyResult }

        let tax = try Money.sumCents(output.taxes.map(Self.cents))
        let tip = try Self.cents(output.tip)
        let itemsSum = Money.sumCents(items.lazy.map(\.totalCents))
        let printedSubtotal = try Self.cents(output.subtotal)
        // Same fill-in rules as the basic parser.
        let inferredSubtotal = items.isEmpty ? Money.clampedCents(Decimal(total) - Decimal(tax) - Decimal(tip)) : itemsSum
        let subtotal = printedSubtotal != 0 ? printedSubtotal : inferredSubtotal
        let finalTotal = total > 0 ? total : Money.sumCents([subtotal, tax, tip])
        guard [tax, itemsSum, subtotal, finalTotal].allSatisfy(Money.isValidAmount)
        else { throw Self.invalidAmount }

        // Prefer the model's date text; if it is missing or unparseable, look
        // for a date in the raw OCR text; otherwise use today.
        let date = dateParser.parseDate(in: output.dateText)
            ?? dateParser.parseDate(in: rawText)
            ?? now

        return ReceiptDraft(
            merchant: output.merchant.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date,
            category: output.category,
            lineItems: items,
            subtotalCents: subtotal,
            taxCents: tax,
            tipCents: tip,
            totalCents: finalTotal,
            rawText: rawText,
            extractionMethod: .ai
        )
    }

    private static var invalidAmount: AIExtractionError {
        .failed("An extracted price, quantity or total is out of range.")
    }

    private static func cents(_ value: Double) throws -> Int64 {
        guard let cents = Money.cents(from: value) else { throw invalidAmount }
        return cents
    }

    /// Fills in whichever of unit price / line total the model left at 0.
    private static func lineItem(_ item: ModelReceiptOutput.Item) throws -> LineItemDraft? {
        let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let quantity = max(1, item.quantity)
        var unit = try cents(item.unitPrice)
        var total = try cents(item.lineTotal)
        guard let calculated = Money.lineTotal(unitPriceCents: unit, quantity: quantity)
        else { throw invalidAmount }
        if total == 0 { total = calculated }
        if unit == 0 { unit = total / Int64(quantity) }
        return LineItemDraft(name: name, quantity: quantity, unitPriceCents: unit, totalCents: total)
    }
}
