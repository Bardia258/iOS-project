import Foundation

/// Spending in one category.
public struct CategoryTotal: Identifiable, Equatable, Sendable {
    public var category: ReceiptCategory
    public var cents: Int64
    public var id: ReceiptCategory { category }
}

/// Spending in one calendar month.
public struct MonthTotal: Identifiable, Equatable, Sendable {
    /// Midnight on the 1st of the month.
    public var monthStart: Date
    public var cents: Int64
    public var id: Date { monthStart }
}

/// How a budget is doing.
public enum BudgetStatus: Equatable, Sendable {
    case onTrack
    /// 80% or more used.
    case nearLimit
    /// More than 100% used.
    case over
}

/// One budget with this month's spending against it.
public struct BudgetUsage: Identifiable, Equatable, Sendable {
    public var budget: BudgetRecord
    public var spentCents: Int64
    public var id: UUID { budget.id }

    /// Share of the warning threshold.
    public static let nearLimitFraction = 0.8

    public var remainingCents: Int64 { budget.limitCents - spentCents }

    /// 0 = nothing spent, 1 = exactly at the limit, above 1 = over.
    public var fraction: Double {
        budget.limitCents > 0 ? Double(spentCents) / Double(budget.limitCents) : 0
    }

    public var status: BudgetStatus {
        if spentCents > budget.limitCents { return .over }
        if fraction >= Self.nearLimitFraction { return .nearLimit }
        return .onTrack
    }

    public var title: String { budget.category?.displayName ?? "Overall" }
    public var systemImage: String { budget.category?.systemImage ?? "chart.pie" }
}

/// Pure functions behind the dashboard and budgets screens. "Spending" is a
/// receipt's total, including tax and tip, counted in the month of its
/// purchase date. The calendar is injectable so tests don't depend on the
/// device's time zone.
public struct SpendingStats: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func monthStart(for date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    public func receipts(_ receipts: [ReceiptRecord], inMonthOf date: Date) -> [ReceiptRecord] {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return [] }
        // DateInterval.contains includes the end instant (the next month's
        // first moment), so compare manually with a half-open range.
        return receipts.filter { $0.date >= interval.start && $0.date < interval.end }
    }

    public func monthTotal(_ receipts: [ReceiptRecord], month: Date) -> Int64 {
        self.receipts(receipts, inMonthOf: month).reduce(0) { $0 + $1.totalCents }
    }

    /// Non-zero categories, largest first (ties in the usual category order).
    public func totalsByCategory(_ receipts: [ReceiptRecord], month: Date) -> [CategoryTotal] {
        var totals: [ReceiptCategory: Int64] = [:]
        for receipt in self.receipts(receipts, inMonthOf: month) {
            totals[receipt.category, default: 0] += receipt.totalCents
        }
        let order = ReceiptCategory.allCases
        return totals
            .filter { $0.value != 0 }
            .map { CategoryTotal(category: $0.key, cents: $0.value) }
            .sorted {
                $0.cents != $1.cents ? $0.cents > $1.cents
                    : (order.firstIndex(of: $0.category) ?? 0) < (order.firstIndex(of: $1.category) ?? 0)
            }
    }

    /// The last `count` months ending with `month`, oldest first, including
    /// months with no spending.
    public func spendByMonth(_ receipts: [ReceiptRecord], endingIn month: Date, count: Int = 6) -> [MonthTotal] {
        let last = monthStart(for: month)
        return (0..<max(count, 0)).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .month, value: -offset, to: last) else { return nil }
            return MonthTotal(monthStart: start, cents: monthTotal(receipts, month: start))
        }
    }

    /// Each budget with its spending: the overall budget counts every
    /// receipt, a category budget only that category.
    public func budgetUsage(_ budgets: [BudgetRecord], receipts: [ReceiptRecord], month: Date) -> [BudgetUsage] {
        let inMonth = self.receipts(receipts, inMonthOf: month)
        return budgets.map { budget in
            let spent = inMonth
                .filter { budget.category == nil || $0.category == budget.category }
                .reduce(Int64(0)) { $0 + $1.totalCents }
            return BudgetUsage(budget: budget, spentCents: spent)
        }
    }

    /// Newest receipts by purchase date.
    public func recentReceipts(_ receipts: [ReceiptRecord], limit: Int = 5) -> [ReceiptRecord] {
        Array(receipts.sorted { $0.date > $1.date }.prefix(limit))
    }
}
