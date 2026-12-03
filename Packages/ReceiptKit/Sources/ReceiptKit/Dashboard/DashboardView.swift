import Charts
import SwiftUI

/// Spending overview for one month: total against the overall budget,
/// over-budget warnings, a donut chart by category, spending over the last
/// six months, and recent receipts.
@MainActor
public struct DashboardView: View {
    @Environment(ReceiptLibrary.self) private var library
    /// Any date inside the month being shown.
    @State private var month = Date()
    @State private var scanRequest: ScanRequest?

    private let stats = SpendingStats()

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                monthPicker
                if library.isLoaded && library.receipts.isEmpty {
                    emptyState
                } else {
                    summaryCard
                    warnings
                    categoryCard
                    monthlyCard
                    recentCard
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Dashboard")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: Route.budgets) {
                    Label("Budgets", systemImage: "chart.bar.doc.horizontal")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                AddReceiptMenu { scanRequest = ScanRequest(source: $0) }
            }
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

    // MARK: - Derived data

    private var monthReceipts: [ReceiptRecord] { stats.receipts(library.receipts, inMonthOf: month) }
    private var monthTotal: Int64 { stats.monthTotal(library.receipts, month: month) }
    private var categoryTotals: [CategoryTotal] { stats.totalsByCategory(library.receipts, month: month) }
    private var usages: [BudgetUsage] { stats.budgetUsage(library.budgets, receipts: library.receipts, month: month) }
    private var overallUsage: BudgetUsage? { usages.first { $0.budget.isOverall } }
    private var isCurrentMonth: Bool { stats.monthStart(for: month) == stats.monthStart(for: Date()) }

    // MARK: - Month picker

    private var monthPicker: some View {
        HStack {
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.left").padding(8)
            }
            .accessibilityLabel("Previous month")

            Spacer()
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()

            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.right").padding(8)
            }
            .disabled(isCurrentMonth)
            .accessibilityLabel("Next month")
        }
    }

    private func shiftMonth(_ delta: Int) {
        month = stats.calendar.date(byAdding: .month, value: delta, to: month) ?? month
    }

    // MARK: - Cards

    private var summaryCard: some View {
        DashboardCard(title: "Spent this month") {
            VStack(alignment: .leading, spacing: 12) {
                Text(Money.format(cents: monthTotal))
                    .font(.largeTitle.bold().monospacedDigit())
                    .accessibilityLabel("Spent: \(Money.format(cents: monthTotal))")
                Text("\(monthReceipts.count) receipt\(monthReceipts.count == 1 ? "" : "s")")
                    .foregroundStyle(.secondary)

                if let overallUsage {
                    BudgetUsageRow(usage: overallUsage)
                } else {
                    NavigationLink(value: Route.budgets) {
                        Label("Set a monthly budget", systemImage: "plus.circle")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var warnings: some View {
        let flagged = usages.filter { $0.status != .onTrack }
        if !flagged.isEmpty {
            DashboardCard(title: "Budget alerts") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(flagged) { usage in
                        if usage.status == .over {
                            BannerView(kind: .warning,
                                       title: "\(usage.title) is over budget",
                                       message: "Spent \(Money.format(cents: usage.spentCents)) of \(Money.format(cents: usage.budget.limitCents)), \(Money.format(cents: -usage.remainingCents)) over.",
                                       systemImage: "exclamationmark.triangle.fill")
                        } else {
                            BannerView(kind: .info,
                                       title: "\(usage.title) is nearly at its budget",
                                       message: "\(Int((usage.fraction * 100).rounded()))% used, \(Money.format(cents: usage.remainingCents)) left.",
                                       systemImage: "exclamationmark.circle")
                        }
                    }
                }
            }
        }
    }

    private var categoryCard: some View {
        DashboardCard(title: "By category") {
            if categoryTotals.isEmpty {
                Text("No spending this month.").foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    Chart(categoryTotals) { total in
                        SectorMark(angle: .value("Amount", Double(total.cents) / 100),
                                   innerRadius: .ratio(0.6),
                                   angularInset: 1.5)
                            .foregroundStyle(by: .value("Category", total.category.displayName))
                            .cornerRadius(3)
                            .accessibilityLabel(total.category.displayName)
                            .accessibilityValue(Money.format(cents: total.cents))
                    }
                    .chartLegend(.hidden)
                    .frame(height: 220)

                    // A text legend with amounts and shares, so the chart is
                    // readable without telling colours apart.
                    ForEach(categoryTotals) { total in
                        HStack {
                            Label(total.category.displayName, systemImage: total.category.systemImage)
                            Spacer()
                            Text(Money.format(cents: total.cents)).monospacedDigit()
                            Text(percent(total.cents))
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 44, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private var monthlyCard: some View {
        let months = stats.spendByMonth(library.receipts, endingIn: month)
        let selected = stats.monthStart(for: month)
        return DashboardCard(title: "Last 6 months") {
            Chart(months) { item in
                BarMark(x: .value("Month", item.monthStart, unit: .month),
                        y: .value("Spent", Double(item.cents) / 100))
                    .foregroundStyle(item.monthStart == selected ? Color.accentColor : Color.accentColor.opacity(0.35))
                    .accessibilityLabel(item.monthStart.formatted(.dateTime.month(.wide).year()))
                    .accessibilityValue(Money.format(cents: item.cents))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated), centered: true)
                }
            }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount, format: .currency(code: Money.defaultCurrencyCode).precision(.fractionLength(0)))
                        }
                    }
                }
            }
            .frame(height: 200)
        }
    }

    private var recentCard: some View {
        DashboardCard(title: "Recent receipts") {
            let recent = stats.recentReceipts(library.receipts)
            VStack(spacing: 0) {
                ForEach(recent) { receipt in
                    NavigationLink(value: Route.receiptDetail(receipt.id)) {
                        ReceiptRow(receipt: receipt)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 6)
                    if receipt.id != recent.last?.id { Divider() }
                }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Spending Yet", systemImage: "chart.pie")
        } description: {
            Text("Scan your first receipt to see where your money goes.")
        } actions: {
            Button("Scan Receipt") { scanRequest = ScanRequest(source: .camera) }
                .buttonStyle(.borderedProminent)
            Button("Choose Photo") { scanRequest = ScanRequest(source: .photoLibrary) }
        }
        .padding(.top, 40)
    }

    private func percent(_ cents: Int64) -> String {
        guard monthTotal > 0 else { return "" }
        return (Double(cents) / Double(monthTotal)).formatted(.percent.precision(.fractionLength(0)))
    }
}

/// A titled, rounded card.
@MainActor
struct DashboardCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

#Preview {
    NavigationStack {
        DashboardView().receiptKitDestinations()
    }
    .environment(ReceiptLibrary.demo())
}
