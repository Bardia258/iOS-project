import Observation
import SwiftUI

@MainActor
@Observable
final class SplitHistory {
    private(set) var bills: [SplitBillRecord] = []
    private(set) var isLoaded = false
    private let store: any SplitBillStore

    init(store: any SplitBillStore) {
        self.store = store
    }

    func load() async throws {
        bills = try await store.fetchSplits()
        isLoaded = true
    }

    func save(_ bill: SplitBillRecord, for receipt: ReceiptRecord) async throws {
        try await store.saveSplit(bill, for: receipt)
        bills.insert(bill, at: 0)
    }

    func delete(id: UUID) async throws {
        try await store.deleteSplit(id: id)
        bills.removeAll { $0.id == id }
    }
}

@MainActor
struct SplitHistoryView: View {
    @Environment(SplitHistory.self) private var history
    @State private var query = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var filtered: [SplitBillRecord] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return history.bills }
        return history.bills.filter { bill in
            bill.merchant.localizedStandardContains(search)
                || bill.totals.charges.contains { $0.participant.name.localizedStandardContains(search) }
        }
    }

    var body: some View {
        List {
            ForEach(filtered) { bill in
                NavigationLink {
                    SplitDetailView(bill: bill)
                } label: {
                    LabeledContent {
                        Text(Money.format(cents: bill.totals.totalCents, currencyCode: bill.currencyCode))
                    } label: {
                        Text(bill.merchant)
                        Text(bill.savedAt, format: .dateTime.year().month().day())
                    }
                }
            }
            .onDelete(perform: delete)
        }
        .overlay {
            if !history.isLoaded && isLoading {
                ProgressView("Loading splits…")
            } else if !history.isLoaded {
                ContentUnavailableView {
                    Label("Split History Unavailable", systemImage: "exclamationmark.circle")
                } actions: {
                    Button("Reload") { Task { await load() } }
                }
            } else if history.bills.isEmpty {
                ContentUnavailableView("No Saved Splits", systemImage: "person.2",
                                       description: Text("Open a saved receipt from Receipts and tap Split this bill."))
            } else if history.isLoaded && filtered.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle("Split History")
        .searchable(text: $query, prompt: "Merchant or participant")
        .refreshable { await load() }
        .task { await load() }
        .alert("Split History Error", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do { try await history.load() }
        catch { errorMessage = error.localizedDescription }
    }

    private func delete(at offsets: IndexSet) {
        let ids = offsets.map { filtered[$0].id }
        Task {
            do {
                for id in ids { try await history.delete(id: id) }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

@MainActor
private struct SplitDetailView: View {
    let bill: SplitBillRecord

    var body: some View {
        List {
            Section("Receipt") {
                LabeledContent("Purchase date", value: bill.receiptDate.formatted(date: .abbreviated, time: .omitted))
                LabeledContent("Split saved", value: bill.savedAt.formatted(date: .abbreviated, time: .shortened))
            }
            Section("What Each Person Owes") {
                SplitTotalsRows(totals: bill.totals, currencyCode: bill.currencyCode)
            }
            Section("Items") {
                ForEach(bill.items, id: \.unit.id) { item in
                    let names = bill.totals.charges.filter { item.participantIDs.contains($0.participant.id) }
                    LabeledContent {
                        Text(Money.format(cents: item.unit.cents, currencyCode: bill.currencyCode))
                    } label: {
                        Text(item.unit.label)
                        Text(names.map(\.participant.name).joined(separator: ", "))
                    }
                }
            }
        }
        .navigationTitle(bill.merchant)
        .navigationBarTitleDisplayMode(.inline)
    }
}
