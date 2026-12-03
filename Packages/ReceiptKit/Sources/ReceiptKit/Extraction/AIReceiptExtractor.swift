import Foundation

/// Whether the on-device AI model can be used right now.
public enum AIAvailability: Equatable, Sendable {
    case available
    /// `reason` is a user-facing explanation, e.g. "Apple Intelligence is turned off."
    case unavailable(reason: String)
}

/// Why an AI extraction attempt failed. Each one makes the service fall back
/// to the basic parser.
public enum AIExtractionError: Error, Equatable, Sendable {
    case unavailable(String)
    /// The receipt text was too long for the model's context window.
    case contextWindowExceeded
    /// The model's safety guardrails refused the input.
    case guardrailViolation
    /// The model answered, but with no items and no total.
    case emptyResult
    case failed(String)
}

/// What the model returns, in plain Swift types. Prices are decimal numbers
/// exactly as printed (the model is asked to copy, not calculate); they are
/// converted to cents in Swift by `ModelOutputConverter`.
///
/// Keeping this separate from the `@Generable` types means everything after
/// the model call can be unit tested without the model.
public struct ModelReceiptOutput: Equatable, Sendable {
    public struct Item: Equatable, Sendable {
        public var name: String
        public var quantity: Int
        public var unitPrice: Double
        public var lineTotal: Double

        public init(name: String, quantity: Int, unitPrice: Double, lineTotal: Double) {
            self.name = name
            self.quantity = quantity
            self.unitPrice = unitPrice
            self.lineTotal = lineTotal
        }
    }

    public var merchant: String
    /// The date as printed; parsed by `ReceiptDateParser`.
    public var dateText: String
    public var items: [Item]
    public var subtotal: Double
    /// Each tax line separately (GST, PST...). Summed in Swift, not by the model.
    public var taxes: [Double]
    public var tip: Double
    public var total: Double
    public var category: ReceiptCategory

    public init(merchant: String, dateText: String, items: [Item], subtotal: Double,
                taxes: [Double], tip: Double, total: Double, category: ReceiptCategory) {
        self.merchant = merchant
        self.dateText = dateText
        self.items = items
        self.subtotal = subtotal
        self.taxes = taxes
        self.tip = tip
        self.total = total
        self.category = category
    }
}

/// Extracts receipt fields with an AI model. The real implementation is
/// `FoundationModelsExtractor`; tests use a fake.
public protocol AIReceiptExtractor: Sendable {
    var availability: AIAvailability { get }
    /// Loads the model ahead of time so the first extraction is faster.
    func prewarm()
    /// - Throws: `AIExtractionError`.
    func extract(from text: String) async throws -> ModelReceiptOutput
}
