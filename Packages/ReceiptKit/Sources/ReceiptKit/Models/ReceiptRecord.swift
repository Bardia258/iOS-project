import Foundation

/// How a receipt's data was produced. Shown in the UI so the user knows
/// whether to double-check the values.
public enum ExtractionMethod: String, CaseIterable, Codable, Sendable {
    /// Apple Foundation Models (on-device LLM) extracted the fields.
    case ai
    /// The rule-based fallback parser extracted the fields.
    case basic
    /// The user typed everything in.
    case manual
}

/// A saved receipt. Mirrors the partner's Core Data `Receipt` entity field for
/// field. All money is `Int64` cents to avoid floating-point rounding errors.
public struct ReceiptRecord: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var merchant: String
    /// Purchase date printed on the receipt.
    public var date: Date
    public var subtotalCents: Int64
    public var taxCents: Int64
    public var tipCents: Int64
    public var totalCents: Int64
    public var category: ReceiptCategory
    /// JPEG of the scanned receipt, if one was captured.
    public var imageData: Data?
    /// Full OCR text, kept so the user can compare it with the extracted values.
    public var rawText: String
    public var extractionMethod: ExtractionMethod
    /// When the record was saved in the app.
    public var createdAt: Date
    public var lineItems: [LineItemRecord]

    public init(
        id: UUID = UUID(),
        merchant: String,
        date: Date,
        subtotalCents: Int64,
        taxCents: Int64,
        tipCents: Int64,
        totalCents: Int64,
        category: ReceiptCategory,
        imageData: Data? = nil,
        rawText: String = "",
        extractionMethod: ExtractionMethod,
        createdAt: Date = Date(),
        lineItems: [LineItemRecord] = []
    ) {
        self.id = id
        self.merchant = merchant
        self.date = date
        self.subtotalCents = subtotalCents
        self.taxCents = taxCents
        self.tipCents = tipCents
        self.totalCents = totalCents
        self.category = category
        self.imageData = imageData
        self.rawText = rawText
        self.extractionMethod = extractionMethod
        self.createdAt = createdAt
        self.lineItems = lineItems
    }

    /// Line items in their printed order.
    public var sortedLineItems: [LineItemRecord] {
        lineItems.sorted { $0.sortIndex < $1.sortIndex }
    }
}

/// One line on a receipt. Mirrors the partner's Core Data `LineItem` entity.
public struct LineItemRecord: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var quantity: Int
    public var unitPriceCents: Int64
    /// Price for the whole line as printed (usually quantity × unit price,
    /// but taken from the receipt rather than computed).
    public var totalCents: Int64
    /// Position on the receipt, so the order survives persistence.
    public var sortIndex: Int

    public init(
        id: UUID = UUID(),
        name: String,
        quantity: Int = 1,
        unitPriceCents: Int64,
        totalCents: Int64,
        sortIndex: Int
    ) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.unitPriceCents = unitPriceCents
        self.totalCents = totalCents
        self.sortIndex = sortIndex
    }
}
