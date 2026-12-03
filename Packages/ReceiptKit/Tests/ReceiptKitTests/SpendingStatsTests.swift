import XCTest
@testable import ReceiptKit

final class SpendingStatsTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private var stats: SpendingStats { SpendingStats(calendar: calendar) }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func receipt(_ cents: Int64, _ category: ReceiptCategory, _ date: Date) -> ReceiptRecord {
        ReceiptRecord(merchant: "M", date: date, subtotalCents: cents, taxCents: 0, tipCents: 0,
                      totalCents: cents, category: category, extractionMethod: .manual)
    }

    private lazy var receipts: [ReceiptRecord] = [
        receipt(1_000, .groceries, date(2026, 11, 1, 0)),   // first instant-ish of November
        receipt(2_500, .dining, date(2026, 11, 15)),
        receipt(500, .dining, date(2026, 11, 30, 23)),       // last hour of November
        receipt(4_000, .transport, date(2026, 10, 31, 23)),  // October
        receipt(700, .groceries, date(2026, 12, 1, 0)),      // December
        receipt(300, .health, date(2026, 7, 4)),
    ]

    func testMonthTotalUsesHalfOpenMonth() {
        XCTAssertEqual(stats.monthTotal(receipts, month: date(2026, 11, 20)), 4_000)
        XCTAssertEqual(stats.monthTotal(receipts, month: date(2026, 10, 1)), 4_000)
        XCTAssertEqual(stats.monthTotal(receipts, month: date(2026, 12, 2)), 700)
        XCTAssertEqual(stats.monthTotal(receipts, month: date(2026, 1, 1)), 0)
    }

    func testTotalsByCategorySortedLargestFirst() {
        let totals = stats.totalsByCategory(receipts, month: date(2026, 11, 5))
        XCTAssertEqual(totals.map(\.category), [.dining, .groceries])
        XCTAssertEqual(totals.map(\.cents), [3_000, 1_000])
        XCTAssertTrue(stats.totalsByCategory([], month: date(2026, 11, 5)).isEmpty)
    }

    func testSpendByMonthIncludesEmptyMonthsOldestFirst() {
        let months = stats.spendByMonth(receipts, endingIn: date(2026, 12, 15), count: 6)
        XCTAssertEqual(months.count, 6)
        XCTAssertEqual(months.map { calendar.component(.month, from: $0.monthStart) }, [7, 8, 9, 10, 11, 12])
        XCTAssertEqual(months.map(\.cents), [300, 0, 0, 4_000, 4_000, 700])
    }

    func testSpendByMonthAcrossYearBoundary() {
        let months = stats.spendByMonth([], endingIn: date(2027, 2, 1), count: 3)
        XCTAssertEqual(months.map { calendar.component(.month, from: $0.monthStart) }, [12, 1, 2])
    }

    func testBudgetUsage() {
        let budgets = [
            BudgetRecord(category: nil, limitCents: 10_000),
            BudgetRecord(category: .dining, limitCents: 2_000),
            BudgetRecord(category: .groceries, limitCents: 1_200),
            BudgetRecord(category: .health, limitCents: 5_000),
        ]
        let usage = stats.budgetUsage(budgets, receipts: receipts, month: date(2026, 11, 10))
        XCTAssertEqual(usage.map(\.spentCents), [4_000, 3_000, 1_000, 0])
        XCTAssertEqual(usage.map(\.status), [.onTrack, .over, .nearLimit, .onTrack])
        XCTAssertEqual(usage[1].remainingCents, -1_000)
        XCTAssertEqual(usage[1].fraction, 1.5, accuracy: 0.0001)
        XCTAssertEqual(usage[0].title, "Overall")
        XCTAssertEqual(usage[1].title, "Dining")
    }

    func testExactlyAtLimitIsNearLimitNotOver() {
        let usage = BudgetUsage(budget: BudgetRecord(category: nil, limitCents: 1_000), spentCents: 1_000)
        XCTAssertEqual(usage.status, .nearLimit)
        XCTAssertEqual(BudgetUsage(budget: BudgetRecord(category: nil, limitCents: 1_000), spentCents: 799).status, .onTrack)
        XCTAssertEqual(BudgetUsage(budget: BudgetRecord(category: nil, limitCents: 0), spentCents: 0).fraction, 0)
    }

    func testRecentReceipts() {
        let recent = stats.recentReceipts(receipts, limit: 2)
        XCTAssertEqual(recent.map(\.totalCents), [700, 500])
    }
}

final class BudgetValidatorTests: XCTestCase {
    private let existing = [BudgetRecord(category: nil, limitCents: 100_000),
                            BudgetRecord(category: .dining, limitCents: 20_000)]

    func testLimitMustBePositive() {
        XCTAssertEqual(BudgetValidator.validate(limitCents: 0, category: .health, editingID: nil, existing: existing),
                       .limitMustBePositive)
        XCTAssertEqual(BudgetValidator.validate(limitCents: -5, category: .health, editingID: nil, existing: existing),
                       .limitMustBePositive)
    }

    func testRejectsDuplicateScope() {
        XCTAssertEqual(BudgetValidator.validate(limitCents: 500, category: .dining, editingID: nil, existing: existing),
                       .duplicate(.dining))
        XCTAssertEqual(BudgetValidator.validate(limitCents: 500, category: nil, editingID: nil, existing: existing),
                       .duplicate(nil))
    }

    func testEditingItselfIsAllowed() {
        XCTAssertNil(BudgetValidator.validate(limitCents: 500, category: .dining,
                                              editingID: existing[1].id, existing: existing))
    }

    func testValidNewBudget() {
        XCTAssertNil(BudgetValidator.validate(limitCents: 500, category: .health, editingID: nil, existing: existing))
    }

    func testMessages() {
        XCTAssertTrue(BudgetValidationError.duplicate(.dining).message.contains("Dining"))
        XCTAssertTrue(BudgetValidationError.duplicate(nil).message.contains("overall"))
        XCTAssertFalse(BudgetValidationError.limitMustBePositive.message.isEmpty)
    }
}

final class DemoDataTests: XCTestCase {
    func testDemoReceiptsCoverSixMonthsWithSamplesThisMonth() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let stats = SpendingStats(calendar: calendar)

        for day in [1, 2, 15, 28] {
            let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 1))!
            let receipts = SampleData.demoReceipts(now: now, calendar: calendar)

            let thisMonth = stats.receipts(receipts, inMonthOf: now)
            XCTAssertEqual(Set(thisMonth.map(\.id)), Set(SampleData.receipts.map(\.id)), "day \(day)")
            XCTAssertTrue(thisMonth.allSatisfy { $0.date <= now }, "no future receipts (day \(day))")

            let months = stats.spendByMonth(receipts, endingIn: now)
            XCTAssertTrue(months.allSatisfy { $0.cents > 0 }, "every month has spending")
            XCTAssertEqual(Set(receipts.map(\.id)).count, receipts.count, "IDs are unique")
        }
    }

    func testDemoBudgetsShowOverAndNearLimit() {
        let now = Date()
        let usage = SpendingStats().budgetUsage(SampleData.demoBudgets,
                                                receipts: SampleData.demoReceipts(now: now), month: now)
        XCTAssertEqual(usage.first { $0.budget.category == .dining }?.status, .over)
        XCTAssertEqual(usage.first { $0.budget.category == .groceries }?.status, .nearLimit)
    }

    @MainActor
    func testDemoLibrary() {
        let library = ReceiptLibrary.demo()
        XCTAssertTrue(library.isLoaded)
        XCTAssertGreaterThan(library.receipts.count, 3)
        XCTAssertEqual(library.budgets.count, 3)
    }
}
