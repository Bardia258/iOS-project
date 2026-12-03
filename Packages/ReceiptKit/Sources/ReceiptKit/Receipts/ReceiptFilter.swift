import Foundation

/// Search text and category filter for the receipts list.
public struct ReceiptFilter: Equatable, Sendable {
    public var searchText: String
    /// `nil` shows all categories.
    public var category: ReceiptCategory?

    public init(searchText: String = "", category: ReceiptCategory? = nil) {
        self.searchText = searchText
        self.category = category
    }

    public var isActive: Bool {
        category != nil || !trimmedSearch.isEmpty
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Matching receipts, newest first. Search looks at the merchant, item
    /// names and category name, ignoring case and accents ("cafe" finds "Café").
    public func apply(to receipts: [ReceiptRecord]) -> [ReceiptRecord] {
        let query = trimmedSearch
        return receipts
            .filter { category == nil || $0.category == category }
            .filter { receipt in
                guard !query.isEmpty else { return true }
                let fields = [receipt.merchant, receipt.category.displayName] + receipt.lineItems.map(\.name)
                return fields.contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            }
            .sorted { $0.date > $1.date }
    }
}
