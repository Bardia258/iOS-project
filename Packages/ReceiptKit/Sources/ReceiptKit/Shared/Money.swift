import Foundation

/// Converts between stored money (`Int64` cents) and the outside world
/// (display strings, OCR/typed text, decimal numbers from the AI model).
///
/// Money is stored as whole cents because `Double` cannot represent most
/// decimal amounts exactly (0.1 + 0.2 != 0.3). Conversions use `Decimal`, which
/// is base 10, and round with banker's rounding (round half to even): an exact
/// half cent goes to the nearest even cent, so rounding errors do not
/// systematically push totals up the way "always round half up" does.
public enum Money {

    /// Upper bound on amounts we accept (±$100 trillion). This is far outside any
    /// real receipt and keeps every conversion safely inside `Int64`.
    static let maxAbsCents: Int64 = 10_000_000_000_000_000

    /// POSIX locale: "." decimal point, no grouping. Used to build `Decimal`s
    /// from normalized strings, independent of the user's region settings.
    private static let posix = Locale(identifier: "en_US_POSIX")

    /// The user's currency, falling back to Canadian dollars.
    public static var defaultCurrencyCode: String {
        Locale.current.currency?.identifier ?? "CAD"
    }

    // MARK: - Cents -> display

    /// Formats cents as a localized currency string, e.g. 123456 -> "$1,234.56".
    public static func format(
        cents: Int64,
        currencyCode: String = defaultCurrencyCode,
        locale: Locale = .current
    ) -> String {
        decimal(fromCents: cents).formatted(.currency(code: currencyCode).locale(locale))
    }

    /// Exact decimal value of an amount in cents, e.g. 1999 -> 19.99.
    public static func decimal(fromCents cents: Int64) -> Decimal {
        Decimal(cents) / 100
    }

    // MARK: - Decimal / Double -> cents

    /// Converts a currency amount to cents with banker's rounding.
    /// 12.345 -> 1234, 12.355 -> 1236. Returns `nil` for NaN or out-of-range values.
    public static func cents(from amount: Decimal) -> Int64? {
        guard !amount.isNaN else { return nil }
        var scaled = amount * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .bankers)
        guard abs(rounded) <= Decimal(maxAbsCents) else { return nil }
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    /// Converts a `Double` (e.g. a price returned by the AI model) to cents.
    ///
    /// `Decimal(someDouble)` can pick up binary noise (2.675 becomes
    /// 2.67499999...), so instead we go through Swift's shortest round-trip
    /// string, which is exactly what was printed ("2.675").
    public static func cents(from value: Double) -> Int64? {
        guard value.isFinite,
              let amount = Decimal(string: "\(value)", locale: posix)
        else { return nil }
        return cents(from: amount)
    }

    // MARK: - Text -> cents

    /// Parses a typed or OCR'd amount such as "$1,234.56", "12,99 €", "CAD 4.50",
    /// "(3.00)" or "3.00-" (both negative, as printed for discounts).
    ///
    /// How "." and "," are told apart:
    /// - Both present: whichever comes last is the decimal separator ("1.234,56").
    /// - One separator appearing several times: grouping ("1,234,567").
    /// - One separator appearing once: decimal, unless exactly 3 digits follow
    ///   and it is the locale's grouping separator ("1,234" in en_CA is 1234,
    ///   but "1.789" is 1.789, as on a fuel receipt).
    ///
    /// Returns `nil` if the text is not a well-formed amount.
    public static func cents(from text: String, locale: Locale = .current) -> Int64? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{2212}", with: "-") // Unicode minus sign

        // Accounting style negative: "(3.00)".
        var negative = false
        if s.hasPrefix("("), s.hasSuffix(")") {
            negative = true
            s = String(s.dropFirst().dropLast())
        }

        // Keep only digits, separators and minus signs. This drops currency
        // symbols and codes ("$", "€", "CAD") and spaces.
        var kept = s.filter { $0.isASCII && ($0.isNumber || $0 == "." || $0 == "," || $0 == "-") }

        // A minus is allowed only at the very start or very end.
        if kept.hasPrefix("-") {
            negative.toggle()
            kept.removeFirst()
        } else if kept.hasSuffix("-") {
            negative.toggle()
            kept.removeLast()
        }
        guard !kept.contains("-"), kept.contains(where: \.isNumber) else { return nil }

        guard let normalized = normalize(kept, groupingSeparator: locale.groupingSeparator),
              let amount = Decimal(string: normalized, locale: posix)
        else { return nil }

        return cents(from: negative ? -amount : amount)
    }

    /// Turns digits with "." and "," into a POSIX number string ("1234.56"),
    /// following the rules documented on `cents(from:locale:)`.
    private static func normalize(_ s: String, groupingSeparator: String?) -> String? {
        let dots = s.filter { $0 == "." }.count
        let commas = s.filter { $0 == "," }.count

        let decimalSeparator: Character?
        if dots > 0, commas > 0 {
            decimalSeparator = s.last { $0 == "." || $0 == "," }
        } else if dots + commas == 0 {
            decimalSeparator = nil
        } else {
            let sep: Character = dots > 0 ? "." : ","
            if dots + commas > 1 {
                decimalSeparator = nil // repeated, so it must be grouping
            } else {
                let digitsAfter = s.split(separator: sep, omittingEmptySubsequences: false)[1].count
                let isGrouping = digitsAfter == 3 && groupingSeparator == String(sep)
                decimalSeparator = isGrouping ? nil : sep
            }
        }

        // Split into integer and fraction parts.
        var integerPart = Substring(s)
        var fractionPart = Substring("")
        if let decimalSeparator {
            let parts = s.split(separator: decimalSeparator, omittingEmptySubsequences: false)
            guard parts.count == 2 else { return nil } // decimal separator used twice
            integerPart = parts[0]
            fractionPart = parts[1]
        }
        guard fractionPart.allSatisfy(\.isNumber) else { return nil }

        // Anything left in the integer part that is not a digit is grouping.
        // Validate it: first group 1-3 digits, every later group exactly 3.
        let groups = integerPart.split(omittingEmptySubsequences: false,
                                       whereSeparator: { $0 == "." || $0 == "," })
        if groups.count > 1 {
            guard (1...3).contains(groups[0].count),
                  groups.dropFirst().allSatisfy({ $0.count == 3 })
            else { return nil }
        }
        let integerDigits = groups.joined()
        guard integerDigits.allSatisfy(\.isNumber),
              !(integerDigits.isEmpty && fractionPart.isEmpty)
        else { return nil }

        return (integerDigits.isEmpty ? "0" : integerDigits)
            + (fractionPart.isEmpty ? "" : "." + fractionPart)
    }
}
