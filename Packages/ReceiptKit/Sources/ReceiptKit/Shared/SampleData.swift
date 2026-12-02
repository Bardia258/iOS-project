import Foundation

/// Three realistic receipts (grocery, restaurant with tax and tip, coffee shop)
/// for SwiftUI previews, tests and seeding the in-memory store.
///
/// They live in `Resources/SampleData/sample-receipts.json`. Each one includes
/// the OCR-style `rawText`, so the parser tests can check the extracted values
/// against the expected ones.
public enum SampleData {

    public enum LoadError: Error {
        case missingResource(String)
    }

    /// Loads and decodes the sample receipts. Throws if the JSON is missing or
    /// malformed (the tests call this directly to catch that).
    public static func loadReceipts() throws -> [ReceiptRecord] {
        let name = "sample-receipts"
        // `.process` may or may not flatten the folder depending on platform,
        // so look in both places.
        guard let url = Bundle.module.url(forResource: name, withExtension: "json")
            ?? Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "SampleData")
        else {
            throw LoadError.missingResource("\(name).json")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([ReceiptRecord].self, from: Data(contentsOf: url))
    }

    /// The sample receipts, or an empty array if they fail to load (previews
    /// should not crash; `SampleDataTests` fails loudly instead).
    public static let receipts: [ReceiptRecord] = (try? loadReceipts()) ?? []

    public static var grocery: ReceiptRecord? { receipts.first { $0.category == .groceries } }
    public static var restaurant: ReceiptRecord? { receipts.first { $0.merchant == "Harbourview Bistro" } }
    public static var coffee: ReceiptRecord? { receipts.first { $0.merchant == "Northshore Coffee Co." } }

    /// Sample budgets: an overall monthly limit plus two category limits.
    public static let budgets: [BudgetRecord] = [
        BudgetRecord(category: nil, limitCents: 150_000),
        BudgetRecord(category: .groceries, limitCents: 50_000),
        BudgetRecord(category: .dining, limitCents: 25_000),
    ]
}
