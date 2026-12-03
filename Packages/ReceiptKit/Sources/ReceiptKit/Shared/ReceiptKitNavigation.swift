import SwiftUI

/// Handles every `Route` inside a `NavigationStack`.
///
/// Until integration, `.splitter` shows `SplitterPlaceholderView`. At
/// integration the app passes the partner's view:
///
///     .receiptKitDestinations { receipt in BillSplitterView(receipt: receipt) }
@MainActor
struct ReceiptKitDestinations<Splitter: View>: ViewModifier {
    let splitter: (ReceiptRecord) -> Splitter
    @Environment(ReceiptLibrary.self) private var library

    func body(content: Content) -> some View {
        content.navigationDestination(for: Route.self) { route in
            switch route {
            case .receiptDetail(let id):
                ReceiptDetailView(receiptID: id)
            case .budgets:
                BudgetsView()
            case .splitter(let id):
                if let receipt = library.receipt(id: id) {
                    splitter(receipt)
                } else {
                    ContentUnavailableView("Receipt Not Found", systemImage: "questionmark.folder")
                }
            }
        }
    }
}

extension View {
    /// Adds ReceiptKit's navigation destinations, with a placeholder splitter.
    @MainActor
    public func receiptKitDestinations() -> some View {
        modifier(ReceiptKitDestinations(splitter: { SplitterPlaceholderView(receipt: $0) }))
    }

    /// Adds ReceiptKit's navigation destinations, with the given bill splitter.
    @MainActor
    public func receiptKitDestinations<Splitter: View>(
        splitter: @escaping (ReceiptRecord) -> Splitter
    ) -> some View {
        modifier(ReceiptKitDestinations(splitter: splitter))
    }

    /// Shows the library's `errorMessage` as an alert.
    @MainActor
    func libraryErrorAlert(_ library: ReceiptLibrary) -> some View {
        alert("Something Went Wrong",
              isPresented: Binding(get: { library.errorMessage != nil },
                                   set: { if !$0 { library.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.errorMessage ?? "")
        }
    }
}

/// Stands in for the partner's `BillSplitterView(receipt:)` until integration.
@MainActor
public struct SplitterPlaceholderView: View {
    let receipt: ReceiptRecord

    public init(receipt: ReceiptRecord) {
        self.receipt = receipt
    }

    public var body: some View {
        ContentUnavailableView {
            Label("Bill Splitter", systemImage: "person.2")
        } description: {
            Text("The AI bill splitter for \(receipt.merchant) (\(Money.format(cents: receipt.totalCents))) will appear here once the app is integrated.")
        }
        .navigationTitle("Split Bill")
    }
}
