import Foundation

/// Helpers for reading one line of receipt text: finding a trailing price and
/// deciding what kind of line it is.
enum ReceiptLine {

    // MARK: - Prices

    /// Splits "AVOCADO 3.98" into ("AVOCADO", 398). A trailing tax flag such as
    /// "GP", "T" or "*" after the price is ignored ("SPARKLING WTR 6.99 GP").
    /// Returns `nil` if the line doesn't end with a price.
    static func splitTrailingPrice(_ line: String, locale: Locale) -> (label: String, cents: Int64)? {
        var tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
        if tokens.count >= 2, isTaxFlag(tokens[tokens.count - 1]), isPrice(tokens[tokens.count - 2]) {
            tokens.removeLast()
        }
        guard let last = tokens.last, isPrice(last),
              let cents = Money.cents(from: last, locale: locale)
        else { return nil }

        var labelTokens = tokens.dropLast()
        // "TOTAL $ 29.55": drop a currency symbol left on its own.
        if labelTokens.last == "$" { labelTokens.removeLast() }
        return (labelTokens.joined(separator: " "), cents)
    }

    /// A price as printed on a receipt: exactly two decimals, optional "$",
    /// optional minus or parentheses. "3.98", "$1,234.56", "-1.00", "1.00-",
    /// "(2.50)", "12,99". Plain integers ("12") and phone numbers are not prices.
    static func isPrice(_ token: String) -> Bool {
        var t = Substring(token)
        if t.hasPrefix("("), t.hasSuffix(")") { t = t.dropFirst().dropLast() }
        if t.hasPrefix("-") { t = t.dropFirst() } else if t.hasSuffix("-") { t = t.dropLast() }
        if t.hasPrefix("$") { t = t.dropFirst() }

        guard t.count >= 4 else { return false }
        let separatorIndex = t.index(t.endIndex, offsetBy: -3)
        let separator = t[separatorIndex]
        guard separator == "." || separator == "," else { return false }

        let fraction = t[t.index(after: separatorIndex)...]
        let whole = t[..<separatorIndex]
        guard fraction.allSatisfy(\.isASCIIDigit),
              let first = whole.first, first.isASCIIDigit
        else { return false }
        // Grouping commas are allowed only when "." is the decimal separator.
        return whole.allSatisfy { $0.isASCIIDigit || ($0 == "," && separator == ".") }
    }

    /// Tax-code flags some stores print after the price.
    static func isTaxFlag(_ token: String) -> Bool {
        token == "*" || (1...2).contains(token.count) && token.allSatisfy { $0.isASCII && $0.isUppercase }
    }

    // MARK: - Line kinds

    enum Kind: Equatable {
        case subtotal
        case tax
        /// "TOTAL TAX": already the sum of the tax lines above it.
        case taxTotal
        case tip
        case total
        case amountDue
        /// A balance can describe the amount left after payment.
        case balance
        /// Card, cash, change lines: they repeat the total, so they are ignored.
        case payment
        /// "TOTAL SAVINGS", "YOU SAVED": informational, ignored.
        case savings
        /// Anything else: a candidate line item.
        case other
    }

    private static let taxWords: Set<String> = ["TAX", "TAXES", "GST", "PST", "HST", "QST", "VAT"]
    private static let tipWords: Set<String> = ["TIP", "TIPS", "GRATUITY"]
    private static let paymentWords: Set<String> = [
        "VISA", "MASTERCARD", "MC", "AMEX", "DEBIT", "CREDIT", "CASH", "CHANGE", "TENDER",
        "TENDERED", "CARD", "INTERAC", "AUTH", "APPROVED", "PAID", "PAYMENT",
    ]

    /// Classifies a line by its label (the text before the price). Keyword rules
    /// look mostly at the first word so item names like "Q-TIPS" or "TAXI
    /// SNACKS" are not mistaken for tips or tax.
    static func kind(ofLabel label: String) -> Kind {
        let words = label.uppercased()
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
        guard let first = words.first else { return .other }
        let joined = " " + words.joined(separator: " ") + " "
        let isShort = words.count <= 3

        if joined.contains(" SUBTOTAL ") || joined.contains(" SUB TOTAL ") { return .subtotal }
        if words.contains("TOTAL"), words.contains(where: { $0.hasPrefix("SAV") }) { return .savings }
        if joined.contains(" YOU SAVED ") { return .savings }
        if taxWords.contains(first) || (isShort && words.contains(where: taxWords.contains)) {
            return words.contains("TOTAL") ? .taxTotal : .tax
        }
        if tipWords.contains(first) { return .tip }
        if paymentWords.contains(first) { return .payment }
        if isShort && (first == "BALANCE" || joined.contains(" BALANCE DUE ")) { return .balance }
        if isShort && (joined.contains(" AMOUNT DUE ") || joined.contains(" TOTAL DUE ")) { return .amountDue }
        if isShort && words.contains("TOTAL") { return .total }
        return .other
    }
}

extension Character {
    /// 0-9 only. `isNumber` also accepts other scripts' digits and fractions.
    var isASCIIDigit: Bool { isASCII && isNumber }
}
