import Foundation

/// Editable copy of a receipt that the review screen works on.
///
/// Extraction (AI or basic parser) produces a draft, the user corrects it, and
/// only then is it turned into a `ReceiptRecord` and saved. Keeping the draft
/// separate means a cancelled edit never touches stored data.
public struct ReceiptDraft: Hashable, Sendable {
    /// Set when editing an existing receipt, so saving updates it in place.
    public var existingID: UUID?
    /// Original save time of an existing receipt; `nil` for a new one.
    public var existingCreatedAt: Date?

    public var merchant: String
    public var date: Date
    public var category: ReceiptCategory
    public var lineItems: [LineItemDraft]
    public var subtotalCents: Int64
    public var taxCents: Int64
    public var tipCents: Int64
    public var totalCents: Int64
    public var imageData: Data?
    public var rawText: String
    public var extractionMethod: ExtractionMethod

    public init(
        existingID: UUID? = nil,
        existingCreatedAt: Date? = nil,
        merchant: String = "",
        date: Date = Date(),
        category: ReceiptCategory = .other,
        lineItems: [LineItemDraft] = [],
        subtotalCents: Int64 = 0,
        taxCents: Int64 = 0,
        tipCents: Int64 = 0,
        totalCents: Int64 = 0,
        imageData: Data? = nil,
        rawText: String = "",
        extractionMethod: ExtractionMethod = .manual
    ) {
        self.existingID = existingID
        self.existingCreatedAt = existingCreatedAt
        self.merchant = merchant
        self.date = date
        self.category = category
        self.lineItems = lineItems
        self.subtotalCents = subtotalCents
        self.taxCents = taxCents
        self.tipCents = tipCents
        self.totalCents = totalCents
        self.imageData = imageData
        self.rawText = rawText
        self.extractionMethod = extractionMethod
    }

    /// Starts editing an existing receipt.
    public init(record: ReceiptRecord) {
        self.init(
            existingID: record.id,
            existingCreatedAt: record.createdAt,
            merchant: record.merchant,
            date: record.date,
            category: record.category,
            lineItems: record.sortedLineItems.map(LineItemDraft.init(record:)),
            subtotalCents: record.subtotalCents,
            taxCents: record.taxCents,
            tipCents: record.tipCents,
            totalCents: record.totalCents,
            imageData: record.imageData,
            rawText: record.rawText,
            extractionMethod: record.extractionMethod
        )
    }

    /// Sum of all line totals, used to check against the subtotal.
    public var lineItemsSumCents: Int64 {
        Money.sumCents(lineItems.lazy.map(\.totalCents))
    }

    /// Builds the record to save. Line item `sortIndex` follows the draft's
    /// current order, so reordering in the editor is preserved.
    public func makeRecord(now: Date = Date()) -> ReceiptRecord {
        ReceiptRecord(
            id: existingID ?? UUID(),
            merchant: merchant.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date,
            subtotalCents: subtotalCents,
            taxCents: taxCents,
            tipCents: tipCents,
            totalCents: totalCents,
            category: category,
            imageData: imageData,
            rawText: rawText,
            extractionMethod: extractionMethod,
            createdAt: existingCreatedAt ?? now,
            lineItems: lineItems.enumerated().map { index, item in
                item.makeRecord(sortIndex: index)
            }
        )
    }
}

/// Editable line item inside a `ReceiptDraft`. Order comes from its position
/// in the draft's array, so there is no `sortIndex` here.
public struct LineItemDraft: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var quantity: Int
    public var unitPriceCents: Int64
    public var totalCents: Int64

    public init(
        id: UUID = UUID(),
        name: String = "",
        quantity: Int = 1,
        unitPriceCents: Int64 = 0,
        totalCents: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.unitPriceCents = unitPriceCents
        self.totalCents = totalCents
    }

    public init(record: LineItemRecord) {
        self.init(
            id: record.id,
            name: record.name,
            quantity: record.quantity,
            unitPriceCents: record.unitPriceCents,
            totalCents: record.totalCents
        )
    }

    public func makeRecord(sortIndex: Int) -> LineItemRecord {
        LineItemRecord(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            quantity: quantity,
            unitPriceCents: unitPriceCents,
            totalCents: totalCents,
            sortIndex: sortIndex
        )
    }
}
