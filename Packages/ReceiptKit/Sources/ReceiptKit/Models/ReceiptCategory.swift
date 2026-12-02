import Foundation

/// Spending category of a receipt. Shared with the partner's Core Data model,
/// which stores the `rawValue` string, so never rename existing cases.
public enum ReceiptCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case groceries
    case dining
    case transport
    case shopping
    case entertainment
    case health
    case utilities
    case other

    public var id: String { rawValue }

    /// Human-readable name shown in the UI and read by VoiceOver.
    public var displayName: String {
        switch self {
        case .groceries: "Groceries"
        case .dining: "Dining"
        case .transport: "Transport"
        case .shopping: "Shopping"
        case .entertainment: "Entertainment"
        case .health: "Health"
        case .utilities: "Utilities"
        case .other: "Other"
        }
    }

    /// SF Symbol name, so a category is never signalled by colour alone.
    public var systemImage: String {
        switch self {
        case .groceries: "cart"
        case .dining: "fork.knife"
        case .transport: "car"
        case .shopping: "bag"
        case .entertainment: "ticket"
        case .health: "cross.case"
        case .utilities: "bolt"
        case .other: "tag"
        }
    }
}
