import Foundation

/// Picks a spending category from keywords in the merchant name and item
/// names. Used when the AI model is unavailable. A merchant match counts three
/// times as much as an item match, because "Harbourview Bistro" says more than
/// "fries" does. With no match the category is `.other`.
public struct KeywordCategorizer: Sendable {

    public init() {}

    static let keywords: [ReceiptCategory: [String]] = [
        .groceries: [
            "market", "grocery", "groceries", "foods", "supermarket", "superstore", "safeway",
            "save on", "no frills", "whole foods", "t t", "costco", "produce", "milk", "bread",
            "eggs", "banana", "bananas", "avocado", "cheese", "yogurt", "cereal", "chicken breast",
        ],
        .dining: [
            "restaurant", "bistro", "cafe", "café", "coffee", "espresso", "pizza", "pizzeria", "grill",
            "pub", "bar", "sushi", "burger", "diner", "bakery", "kitchen", "tim hortons",
            "starbucks", "mcdonald", "latte", "cappuccino", "muffin", "tacos", "fries", "lemonade",
            "server", "table", "dine in", "take out",
        ],
        .transport: [
            "gas", "fuel", "petro", "petro canada", "shell", "esso", "chevron", "parking", "park",
            "transit", "translink", "compass", "uber", "lyft", "taxi", "cab", "evo", "car wash",
            "litre", "litres", "unleaded",
        ],
        .shopping: [
            "store", "mart", "walmart", "target", "best buy", "amazon", "ikea", "winners",
            "hardware", "home depot", "canadian tire", "apparel", "clothing", "shoes", "electronics",
            "dollarama", "mall",
        ],
        .entertainment: [
            "cinema", "cineplex", "theatre", "theater", "movie", "movies", "ticket", "tickets",
            "concert", "bowling", "arcade", "museum", "gallery", "netflix", "spotify", "steam",
            "games", "popcorn",
        ],
        .health: [
            "pharmacy", "drug", "drugs", "shoppers drug mart", "london drugs", "rexall", "clinic",
            "dental", "dentist", "medical", "optometrist", "physio", "vitamin", "vitamins", "rx",
            "prescription", "advil", "tylenol",
        ],
        .utilities: [
            "hydro", "bc hydro", "electric", "electricity", "fortis", "telus", "rogers", "bell",
            "shaw", "freedom mobile", "internet", "wireless", "water", "utility", "utilities",
            "phone bill", "gas bill",
        ],
    ]

    public func categorize(merchant: String, itemNames: [String]) -> ReceiptCategory {
        let merchantText = Self.normalize(merchant)
        let itemsText = Self.normalize(itemNames.joined(separator: " "))

        var best: (category: ReceiptCategory, score: Int) = (.other, 0)
        // Iterate in a fixed order so ties always resolve the same way.
        for category in ReceiptCategory.allCases {
            guard let words = Self.keywords[category] else { continue }
            var score = 0
            for word in words {
                let needle = Self.normalize(word)
                if merchantText.contains(needle) { score += 3 }
                if itemsText.contains(needle) { score += 1 }
            }
            if score > best.score { best = (category, score) }
        }
        return best.category
    }

    public func categorize(_ draft: ReceiptDraft) -> ReceiptCategory {
        categorize(merchant: draft.merchant, itemNames: draft.lineItems.map(\.name))
    }

    /// Lowercase, letters and digits only, padded with spaces, so that " bar "
    /// matches the word "bar" but not "barbell".
    static func normalize(_ text: String) -> String {
        let cleaned = text.lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " }
        return " " + String(cleaned).split(separator: " ").joined(separator: " ") + " "
    }
}
