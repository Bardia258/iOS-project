import SwiftUI

/// Omar's whole half of the app in one view, for running before integration:
/// a tab bar with Dashboard and Receipts, each in its own NavigationStack,
/// over an in-memory store seeded with demo data.
///
/// At integration the partner's root `TabView` replaces this, using the same
/// pieces: `DashboardView`, `ReceiptsListView`, `.receiptKitDestinations(...)`
/// and a `ReceiptLibrary` backed by the Core Data store.
@MainActor
public struct ReceiptKitDemoRoot: View {
    @State private var library: ReceiptLibrary

    public init(library: ReceiptLibrary? = nil) {
        _library = State(initialValue: library ?? .demo())
    }

    public var body: some View {
        TabView {
            NavigationStack {
                DashboardView().receiptKitDestinations()
            }
            .tabItem { Label("Dashboard", systemImage: "chart.pie") }

            NavigationStack {
                ReceiptsListView().receiptKitDestinations()
            }
            .tabItem { Label("Receipts", systemImage: "doc.text") }
        }
        .environment(library)
    }
}

extension ReceiptLibrary {
    /// Demo data: the sample receipts this month plus five months of history,
    /// with budgets set so one category is over and one is nearly at its limit.
    public static func demo(now: Date = Date()) -> ReceiptLibrary {
        let receipts = SampleData.demoReceipts(now: now)
        return ReceiptLibrary(store: InMemoryReceiptStore(receipts: receipts, budgets: SampleData.demoBudgets),
                              preloadedReceipts: receipts, budgets: SampleData.demoBudgets)
    }
}

extension SampleData {
    /// Overall $1,500, Groceries $35 (sample month: nearly at limit), Dining
    /// $60 (sample month: over).
    public static let demoBudgets: [BudgetRecord] = [
        BudgetRecord(category: nil, limitCents: 150_000),
        BudgetRecord(category: .groceries, limitCents: 3_500),
        BudgetRecord(category: .dining, limitCents: 6_000),
    ]

    /// The three sample receipts moved into the current month (most recent
    /// first, a few hours apart), plus copies spread over the previous five
    /// months so the monthly chart has something to show. Copies get new IDs.
    public static func demoReceipts(now: Date = Date(), calendar: Calendar = .current) -> [ReceiptRecord] {
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let fixtures = receipts.sorted { $0.date > $1.date }
        var result: [ReceiptRecord] = []

        // This month: keep the originals (same IDs as the fixtures).
        for (index, var receipt) in fixtures.enumerated() {
            let date = now.addingTimeInterval(-Double(index) * 5 * 3600)
            receipt.date = max(date, monthStart.addingTimeInterval(Double(index) * 60))
            receipt.createdAt = receipt.date
            result.append(receipt)
        }

        // History: a different mix each month.
        let copiesPerMonth = [[2, 1, 4], [1, 2, 2], [2, 1, 6], [3, 0, 3], [1, 1, 5]]
        for monthsBack in 1...5 {
            guard let base = calendar.date(byAdding: .month, value: -monthsBack, to: monthStart) else { continue }
            for (fixtureIndex, fixture) in fixtures.enumerated() {
                for copy in 0..<copiesPerMonth[monthsBack - 1][fixtureIndex] {
                    var receipt = fixture
                    receipt.id = UUID()
                    receipt.lineItems = fixture.lineItems.map { item in
                        var item = item
                        item.id = UUID()
                        return item
                    }
                    let day = 2 + (copy * 7 + fixtureIndex * 3) % 25
                    receipt.date = calendar.date(byAdding: .day, value: day, to: base) ?? base
                    receipt.createdAt = receipt.date
                    result.append(receipt)
                }
            }
        }
        return result
    }
}

#Preview {
    ReceiptKitDemoRoot()
}
