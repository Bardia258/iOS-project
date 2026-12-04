import SwiftUI

@MainActor
public struct ReceiptManagerRoot: View {
    private static let currencies = ["CAD", "USD", "EUR", "GBP", "AUD", "NZD"]
    private static var defaultCurrency: String {
        currencies.contains(Money.defaultCurrencyCode) ? Money.defaultCurrencyCode : "CAD"
    }

    @AppStorage("splitCurrency") private var currencyCode = ReceiptManagerRoot.defaultCurrency
    @AppStorage("splitTipPercent") private var defaultTip = 15
    @State private var library: ReceiptLibrary
    @State private var history: SplitHistory

    public init(store: any ReceiptStore & SplitBillStore) {
        _library = State(initialValue: ReceiptLibrary(store: store))
        _history = State(initialValue: SplitHistory(store: store))
    }

    public var body: some View {
        TabView {
            NavigationStack {
                destinations(DashboardView())
            }
            .tabItem { Label("Dashboard", systemImage: "chart.pie") }

            NavigationStack {
                destinations(ReceiptsListView())
            }
            .tabItem { Label("Receipts", systemImage: "doc.text") }

            NavigationStack {
                SplitHistoryView()
            }
            .tabItem { Label("Splits", systemImage: "person.2") }

            NavigationStack {
                Form {
                    Section {
                        Picker("Split currency", selection: $currencyCode) {
                            ForEach(Self.currencies, id: \.self) { code in Text(code).tag(code) }
                        }
                        Stepper("Default extra tip: \(defaultTip)%", value: $defaultTip, in: 0...100)
                    } header: {
                        Text("Bill Splitting")
                    } footer: {
                        Text("The currency changes the display for new splits. Amounts stay the same. Receipts use your device’s currency. The default tip applies to receipts with no printed tip.")
                    }
                    Section {
                        NavigationLink("How AI Works") {
                            AIExplanationView(aiAvailability: SplitAssignmentAI.availability)
                        }
                    }
                }
                .navigationTitle("Settings")
            }
            .tabItem { Label("Settings", systemImage: "gear") }
        }
        .environment(library)
        .environment(history)
    }

    private func destinations<Content: View>(_ content: Content) -> some View {
        content.receiptKitDestinations { receipt in
            BillSplitterView(receipt: receipt, currencyCode: currencyCode, defaultTip: defaultTip)
                .id(receipt.id)
        }
    }
}
