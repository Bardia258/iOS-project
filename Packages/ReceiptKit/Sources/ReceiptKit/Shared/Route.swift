import Foundation

/// Navigation destinations pushed onto a `NavigationStack` path.
///
/// Cases carry IDs rather than whole records, so a destination always loads
/// the latest data from the store.
public enum Route: Hashable, Sendable {
    case receiptDetail(UUID)
    case budgets
    /// Handoff to the partner's `BillSplitterView(receipt:)`. Until integration
    /// this shows a placeholder.
    case splitter(UUID)
}
