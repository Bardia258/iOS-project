import Foundation

/// Rule-based receipt parser: pure Swift, no AI. It is the fallback when the
/// on-device model is unavailable or fails, so the app always works.
///
/// How it reads a receipt, top to bottom:
/// 1. **Merchant:** the first meaningful line (not an address, phone or date).
/// 2. **Date:** the first date found (see `ReceiptDateParser`).
/// 3. **Line items:** lines ending in a price, before the first summary line.
///    Quantities are read from "2 @ 1.99" (on its own line, before the item),
///    "2 LEMONADE @ 4.50 9.00" and "2 x AVOCADO 3.98".
/// 4. **Summary:** SUBTOTAL, tax (GST/PST/HST/TAX...), TIP and TOTAL lines.
///    Card and cash lines are ignored because they repeat the total.
/// 5. **Missing values** are filled in: no subtotal means the item sum, and no
///    total means subtotal + tax + tip. `ReceiptValidator` then flags any
///    numbers that don't add up, for the user to check.
public struct BasicReceiptParser: Sendable {
    public var locale: Locale
    public var dateParser: ReceiptDateParser

    public init(locale: Locale = Locale(identifier: "en_CA"),
                dateParser: ReceiptDateParser = ReceiptDateParser()) {
        self.locale = locale
        self.dateParser = dateParser
    }

    /// Parses OCR text into an editable draft (category is left as `.other`;
    /// `KeywordCategorizer` picks it). `fallbackDate` is used when no date is
    /// printed.
    public func parse(_ text: String, fallbackDate: Date = Date()) -> ReceiptDraft {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }

        var items: [LineItemDraft] = []
        var subtotal: Int64?
        var taxLines: [Int64] = []
        var taxTotal: Int64?
        var tip: Int64?
        var total: Int64?
        var balance: Int64?
        var reachedPayment = false
        var reachedSummary = false
        var pendingQuantity: (count: Int, unitCents: Int64)?

        for line in lines {
            guard let (label, cents) = ReceiptLine.splitTrailingPrice(line, locale: locale) else { continue }

            switch ReceiptLine.kind(ofLabel: label) {
            case .subtotal:
                subtotal = cents
                reachedSummary = true
            case .tax:
                taxLines.append(cents)
                reachedSummary = true
            case .taxTotal:
                taxTotal = cents
                reachedSummary = true
            case .tip:
                tip = cents
                reachedSummary = true
            case .total:
                // Keep the last one: some receipts print TOTAL, then TIP, then a final TOTAL.
                total = cents
                reachedSummary = true
            case .amountDue:
                if !reachedPayment, total == nil || cents > 0 { total = cents }
                reachedSummary = true
            case .balance:
                if !reachedPayment { balance = cents }
                reachedSummary = true
            case .payment:
                reachedPayment = true
            case .savings:
                continue
            case .other:
                guard !reachedSummary else { continue }
                // "2 @ 1.99" on its own line describes the next item.
                if let count = Self.quantityOnly(label) {
                    pendingQuantity = (count, cents)
                    continue
                }
                if var item = Self.lineItem(label: label, totalCents: cents) {
                    if let pending = pendingQuantity {
                        item.quantity = pending.count
                        item.unitPriceCents = pending.unitCents
                        pendingQuantity = nil
                    }
                    items.append(item)
                }
            }
        }

        let tax = taxTotal ?? Money.sumCents(taxLines)
        let tipCents = tip ?? 0
        let printedTotal = total ?? balance
        let itemsSum = Money.sumCents(items.lazy.map(\.totalCents))
        let inferredSubtotal: Int64
        if items.isEmpty, let printedTotal {
            inferredSubtotal = Money.clampedCents(Decimal(printedTotal) - Decimal(tax) - Decimal(tipCents))
        } else {
            inferredSubtotal = itemsSum
        }
        let subtotalCents = subtotal ?? inferredSubtotal

        return ReceiptDraft(
            merchant: Self.merchant(in: lines, dateParser: dateParser),
            date: dateParser.parseDate(in: text) ?? fallbackDate,
            category: .other,
            lineItems: items,
            subtotalCents: subtotalCents,
            taxCents: tax,
            tipCents: tipCents,
            totalCents: printedTotal ?? Money.sumCents([subtotalCents, tax, tipCents]),
            rawText: text,
            extractionMethod: .basic
        )
    }

    // MARK: - Line items

    /// "2 @" or "2 x": a quantity line whose price is the unit price.
    /// "2 a" is accepted too, because Vision often reads a printed "@" as
    /// the letter "a". It only counts in this exact shape (number, symbol,
    /// price, nothing else), so item names containing "a" aren't affected.
    static func quantityOnly(_ label: String) -> Int? {
        let tokens = label.split(separator: " ").map(String.init)
        if tokens.count == 2, let count = Int(tokens[0]), ["@", "a", "x", "X"].contains(tokens[1]) {
            return (1...999).contains(count) ? count : nil
        }
        if tokens.count == 1, let count = quantityPrefix(tokens[0]) { return count }
        return nil
    }

    /// Reads quantity and unit price from an item label, if printed.
    static func lineItem(label: String, totalCents: Int64) -> LineItemDraft? {
        var tokens = label.split(separator: " ").map(String.init)
        var quantity = 1
        var unitCents = totalCents

        // "... @ 4.50": the price after "@" is the unit price.
        if let at = tokens.firstIndex(of: "@"), at + 1 < tokens.count,
           ReceiptLine.isPrice(tokens[at + 1]),
           let unit = Money.cents(from: tokens[at + 1], locale: Locale(identifier: "en_US")) {
            unitCents = unit
            tokens.removeSubrange(at...)
            // Leading bare number is the count when "@" is present: "2 LEMONADE @ 4.50".
            if tokens.count > 1, let count = Int(tokens[0]), (1...999).contains(count) {
                quantity = count
                tokens.removeFirst()
            }
        } else if tokens.count > 2, let count = Int(tokens[0]), (1...999).contains(count),
                  ["x", "X"].contains(tokens[1]) {
            // "2 x AVOCADO"
            quantity = count
            tokens.removeFirst(2)
        } else if tokens.count > 1, let count = quantityPrefix(tokens[0]) {
            // "2x AVOCADO"
            quantity = count
            tokens.removeFirst()
        }

        if quantity > 1, unitCents == totalCents, totalCents % Int64(quantity) == 0 {
            unitCents = totalCents / Int64(quantity)
        }

        let name = prettify(tokens.joined(separator: " "))
        guard name.contains(where: \.isLetter) else { return nil }
        return LineItemDraft(name: name, quantity: quantity, unitPriceCents: unitCents, totalCents: totalCents)
    }

    /// "2x" or "3X" -> 2 or 3.
    private static func quantityPrefix(_ token: String) -> Int? {
        guard token.count >= 2, token.last == "x" || token.last == "X",
              let count = Int(token.dropLast()), (1...999).contains(count)
        else { return nil }
        return count
    }

    // MARK: - Merchant

    private static let skipWords = ["TEL", "PHONE", "FAX", "WWW", "HTTP", ".COM", "RECEIPT", "INVOICE", "GST#", "GST NO", "HST#"]

    /// First of the top few lines that looks like a business name.
    static func merchant(in lines: [String], dateParser: ReceiptDateParser) -> String {
        for line in lines.prefix(6) {
            var candidate = line.trimmingCharacters(in: CharacterSet(charactersIn: "*-=# "))
            let upper = candidate.uppercased()
            if upper.hasPrefix("WELCOME TO ") {
                candidate = String(candidate.dropFirst("WELCOME TO ".count))
            }
            let letters = candidate.filter(\.isLetter).count
            guard letters >= 3,
                  candidate.first?.isASCIIDigit == false,
                  !skipWords.contains(where: upper.contains),
                  ReceiptLine.splitTrailingPrice(candidate, locale: Locale(identifier: "en_US")) == nil,
                  dateParser.parseDate(inLine: candidate) == nil
            else { continue }
            return prettify(candidate)
        }
        return ""
    }

    /// "FRESH VALLEY MARKET" -> "Fresh Valley Market". Words starting with a
    /// digit ("4L", "16OZ") and mixed-case text are left alone.
    static func prettify(_ text: String) -> String {
        guard text == text.uppercased(), text.contains(where: \.isLetter) else { return text }
        return text.split(separator: " ").map { word -> String in
            guard let first = word.first, first.isLetter else { return String(word) }
            return first.uppercased() + word.dropFirst().lowercased()
        }.joined(separator: " ")
    }
}
