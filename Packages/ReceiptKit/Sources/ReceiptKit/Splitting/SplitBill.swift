import Foundation

public struct SplitParticipant: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let name: String

    public init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct SplitUnit: Identifiable, Codable, Hashable, Sendable {
    struct ID: Codable, Hashable, Sendable {
        let lineID: UUID
        let unitIndex: Int
    }

    let id: ID
    let name: String
    let lineNumber: Int
    let quantity: Int
    let cents: Int64

    var label: String {
        if quantity == 1 { return "\(name) (line \(lineNumber))" }
        return "\(name) (line \(lineNumber), \(id.unitIndex + 1) of \(quantity))"
    }
}

typealias SplitAssignments = [SplitUnit.ID: Set<UUID>]

enum SplitTip: Equatable {
    case percent(Int)
    case amount(Int64)
}

struct SplitCharge: Codable, Hashable, Sendable {
    let participant: SplitParticipant
    let subtotalCents: Int64
    let taxCents: Int64
    let receiptTipCents: Int64
    let extraTipCents: Int64

    var totalCents: Int64 { subtotalCents + taxCents + receiptTipCents + extraTipCents }
}

struct SplitTotals: Codable, Hashable, Sendable {
    let charges: [SplitCharge]
    let subtotalCents: Int64
    let taxCents: Int64
    let receiptTipCents: Int64
    let extraTipCents: Int64

    var totalCents: Int64 { subtotalCents + taxCents + receiptTipCents + extraTipCents }
}

public struct SplitBillRecord: Identifiable, Codable, Hashable, Sendable {
    struct AssignedUnit: Codable, Hashable, Sendable {
        let unit: SplitUnit
        let participantIDs: [UUID]
    }

    public let id: UUID
    public let receiptID: UUID
    let merchant: String
    let receiptDate: Date
    public let savedAt: Date
    let currencyCode: String
    let items: [AssignedUnit]
    let totals: SplitTotals

    init(id: UUID, receipt: ReceiptRecord, currencyCode: String, units: [SplitUnit],
         assignments: SplitAssignments, totals: SplitTotals) {
        self.id = id
        self.receiptID = receipt.id
        self.merchant = receipt.merchant
        self.receiptDate = receipt.date
        self.savedAt = Date()
        self.currencyCode = currencyCode
        let participantIDs = totals.charges.map(\.participant.id)
        self.items = units.map { unit in
            AssignedUnit(unit: unit, participantIDs: participantIDs.filter {
                assignments[unit.id]?.contains($0) == true
            })
        }
        self.totals = totals
    }
}

public protocol SplitBillStore: Sendable {
    func fetchSplits() async throws -> [SplitBillRecord]
    func saveSplit(_ bill: SplitBillRecord, for receipt: ReceiptRecord) async throws
    func deleteSplit(id: UUID) async throws
}

enum SplitError: LocalizedError, Equatable {
    case noItems, invalidReceipt, totalsMismatch, invalidParticipants, unassignedItems
    case invalidAssignments, invalidTip, emptyInstructions, inputTooLong
    case modelUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .noItems: "Add at least one priced item in Edit Receipt before splitting this bill."
        case .invalidReceipt: "Use named items, positive quantities, and valid prices. Edit the receipt before splitting."
        case .totalsMismatch: "The item prices, subtotal, tax, tip and total do not reconcile. Check the printed receipt and edit the amounts before splitting."
        case .invalidParticipants: "Add at least one participant. Use unique names."
        case .unassignedItems: "Assign every item to at least one participant."
        case .invalidAssignments: "The suggestions contain invalid or repeated item or participant references. Your assignments are unchanged."
        case .invalidTip: "Enter a valid extra tip amount or a percentage from 0 to 100."
        case .emptyInstructions: "Enter who ordered each item before asking AI."
        case .inputTooLong: "These instructions or unassigned items are too long for one AI request. Shorten the instructions or assign some items manually."
        case .modelUnavailable(let reason): reason
        }
    }
}
