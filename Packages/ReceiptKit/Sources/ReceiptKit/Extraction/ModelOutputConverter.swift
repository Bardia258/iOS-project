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
        let items = output.items.compactMap(Self.lineItem)
        let total = Self.cents(output.total)
        guard !items.isEmpty || total > 0 else { throw AIExtractionError.emptyResult }

        let tax = output.taxes.reduce(Int64(0)) { $0 + Self.cents($1) }
        let tip = Self.cents(output.tip)
        let itemsSum = items.reduce(Int64(0)) { $0 + $1.totalCents }
        // Same fill-in rules as the basic parser.
        let subtotal = Self.cents(output.subtotal) != 0 ? Self.cents(output.subtotal)
            : (items.isEmpty ? total - tax - tip : itemsSum)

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
            totalCents: total > 0 ? total : subtotal + tax + tip,
            rawText: rawText,
            extractionMethod: .ai
        )
    }

    private static func cents(_ value: Double) -> Int64 {
        Money.cents(from: value) ?? 0
    }

    /// Fills in whichever of unit price / line total the model left at 0.
    private static func lineItem(_ item: ModelReceiptOutput.Item) -> LineItemDraft? {
        let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let quantity = max(1, item.quantity)
        var unit = cents(item.unitPrice)
        var total = cents(item.lineTotal)
        if total == 0 { total = unit * Int64(quantity) }
        if unit == 0 { unit = total / Int64(quantity) }
        return LineItemDraft(name: name, quantity: quantity, unitPriceCents: unit, totalCents: total)
    }
}
