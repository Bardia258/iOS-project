import SwiftUI

/// A request to open the scan flow with a given source. `Identifiable` so it
/// can drive `.sheet(item:)`.
struct ScanRequest: Identifiable {
    let id = UUID()
    let source: ScanSource?
}

/// All saved receipts with search, category filter, swipe to delete and an
/// add menu (Scan, Choose Photo, Enter Manually).
///
/// Expects a `ReceiptLibrary` in the environment and to be inside a
/// `NavigationStack` that uses `.receiptKitDestinations()`.
@MainActor
public struct ReceiptsListView: View {
    @Environment(ReceiptLibrary.self) private var library
    @State private var filter = ReceiptFilter()
    @State private var scanRequest: ScanRequest?

    public init() {}

    private var filtered: [ReceiptRecord] { filter.apply(to: library.receipts) }

    public var body: some View {
        List {
            if let category = filter.category {
                Button {
                    filter.category = nil
                } label: {
                    Label("Showing \(category.displayName) only. Tap to show all.", systemImage: "xmark.circle")
                        .font(.subheadline)
                }
            }
            ForEach(filtered) { receipt in
                NavigationLink(value: Route.receiptDetail(receipt.id)) {
                    ReceiptRow(receipt: receipt)
                }
            }
            .onDelete(perform: delete)
        }
        .overlay { emptyState }
        .searchable(text: $filter.searchText, prompt: "Merchant, item or category")
        .navigationTitle("Receipts")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { filterMenu }
            ToolbarItem(placement: .primaryAction) { AddReceiptMenu { scanRequest = ScanRequest(source: $0) } }
        }
        .sheet(item: $scanRequest) { request in
            ScanFlowView(source: request.source, persist: { try await library.persistReviewed($0) })
        }
        .task {
            if !library.isLoaded { await library.load() }
        }
        .refreshable { await library.load() }
        .libraryErrorAlert(library)
    }

    @ViewBuilder
    private var emptyState: some View {
        if library.isLoaded && library.receipts.isEmpty {
            ContentUnavailableView {
                Label("No Receipts Yet", systemImage: "doc.text.magnifyingglass")
            } description: {
                Text("Scan a receipt and the on-device AI will itemize and categorize it for you.")
            } actions: {
                Button("Scan Receipt") { scanRequest = ScanRequest(source: .camera) }
                    .buttonStyle(.borderedProminent)
                Button("Choose Photo") { scanRequest = ScanRequest(source: .photoLibrary) }
            }
        } else if filtered.isEmpty && filter.isActive {
            if filter.searchText.isEmpty {
                ContentUnavailableView("No \(filter.category?.displayName ?? "") Receipts",
                                       systemImage: filter.category?.systemImage ?? "tag",
                                       description: Text("Try another category."))
            } else {
                ContentUnavailableView.search(text: filter.searchText)
            }
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Category", selection: $filter.category) {
                Text("All Categories").tag(ReceiptCategory?.none)
                ForEach(ReceiptCategory.allCases) { category in
                    Label(category.displayName, systemImage: category.systemImage).tag(ReceiptCategory?.some(category))
                }
            }
        } label: {
            Label("Filter by category",
                  systemImage: filter.category == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityValue(filter.category?.displayName ?? "All categories")
    }

    private func delete(at offsets: IndexSet) {
        let ids = offsets.map { filtered[$0].id }
        Task {
            for id in ids { await library.delete(id: id) }
        }
    }
}

/// The + menu: Scan, Choose Photo, Enter Manually.
@MainActor
struct AddReceiptMenu: View {
    let choose: (ScanSource) -> Void

    var body: some View {
        Menu {
            Button { choose(.camera) } label: { Label("Scan Receipt", systemImage: "doc.viewfinder") }
            Button { choose(.photoLibrary) } label: { Label("Choose Photo", systemImage: "photo.on.rectangle") }
            Button { choose(.manual) } label: { Label("Enter Manually", systemImage: "square.and.pencil") }
        } label: {
            Label("Add Receipt", systemImage: "plus")
        }
    }
}
