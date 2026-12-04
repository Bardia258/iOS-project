import XCTest
@testable import ReceiptKit

final class SplitCalculatorTests: XCTestCase {
    private let you = SplitParticipant(name: "You")
    private let alex = SplitParticipant(name: "Alex")
    private let sam = SplitParticipant(name: "Sam")

    func testSinglePersonAndReceiptTip() throws {
        let calculator = try SplitCalculator(receipt: receipt([1_000], tax: 50, tip: 150))
        let totals = try calculator.calculate(participants: [you],
                                              assignments: [calculator.units[0].id: [you.id]],
                                              extraTip: .percent(0))
        XCTAssertEqual(totals.charges.map(\.totalCents), [1_200])
        XCTAssertEqual(totals.receiptTipCents, 150)
        XCTAssertEqual(totals.totalCents, 1_200)
    }

    func testEqualSplitBalancesTiesAcrossComponents() throws {
        let calculator = try SplitCalculator(receipt: receipt([1_001], tax: 1, tip: 1))
        let totals = try calculator.calculate(participants: [you, alex],
                                              assignments: [calculator.units[0].id: [you.id, alex.id]],
                                              extraTip: .amount(1))
        XCTAssertEqual(totals.charges.map(\.totalCents), [502, 502])
        XCTAssertEqual(totals.charges.map(\.subtotalCents), [501, 500])
        XCTAssertEqual(totals.charges.map(\.taxCents), [0, 1])
        assertReconciles(totals)
    }

    func testUnequalContributionsAndProportionalCharges() throws {
        let calculator = try SplitCalculator(receipt: receipt([800, 200], tax: 100, tip: 50))
        let totals = try calculator.calculate(participants: [you, alex, sam],
                                              assignments: [calculator.units[0].id: [you.id],
                                                            calculator.units[1].id: [alex.id]],
                                              extraTip: .percent(15))
        XCTAssertEqual(totals.charges.map(\.totalCents), [1_040, 260, 0])
        XCTAssertEqual(totals.charges.map(\.taxCents), [80, 20, 0])
        XCTAssertEqual(totals.charges.map(\.extraTipCents), [120, 30, 0])
        assertReconciles(totals)
    }

    func testSharedUnitsQuantitiesDuplicateNamesAndOddCents() throws {
        var source = receipt([701, 301], tax: 1)
        source.lineItems[0].quantity = 2
        source.lineItems[0].unitPriceCents = 350
        XCTAssertEqual(source.lineItems[0].name, source.lineItems[1].name)
        let calculator = try SplitCalculator(receipt: source)
        XCTAssertEqual(calculator.units.map(\.cents), [351, 350, 301])
        XCTAssertEqual(Set(calculator.units.map(\.id)).count, 3)
        let totals = try calculator.calculate(participants: [you, alex, sam],
                                              assignments: [calculator.units[0].id: [you.id],
                                                            calculator.units[1].id: [alex.id, sam.id],
                                                            calculator.units[2].id: [you.id, alex.id, sam.id]],
                                              extraTip: .amount(0))
        XCTAssertEqual(totals.charges.map(\.subtotalCents), [452, 275, 275])
        XCTAssertEqual(totals.charges.map(\.totalCents), [453, 275, 275])
        assertReconciles(totals)
    }

    func testEmbeddedTaxAndTipAreCountedOnceAndExcludedFromPercentageBase() throws {
        var source = receipt([1_200], tax: 50, tip: 150)
        source.subtotalCents = 1_000
        source.totalCents = 1_200
        let calculator = try SplitCalculator(receipt: source)
        let totals = try calculator.calculate(participants: [you],
                                              assignments: [calculator.units[0].id: [you.id]],
                                              extraTip: .percent(15))
        XCTAssertTrue(calculator.hasPrintedTip)
        XCTAssertEqual(totals.extraTipCents, 150)
        XCTAssertEqual(totals.taxCents, 0)
        XCTAssertEqual(totals.receiptTipCents, 0)
        XCTAssertEqual(totals.totalCents, 1_350)
    }

    func testAmbiguousChargesAndInvalidReceiptAreRejected() {
        var source = receipt([1_000], tax: 100, tip: 100)
        source.totalCents = 1_100
        XCTAssertThrowsError(try SplitCalculator(receipt: source)) {
            XCTAssertEqual($0 as? SplitError, .totalsMismatch)
        }
        XCTAssertThrowsError(try SplitCalculator(receipt: receipt([]))) {
            XCTAssertEqual($0 as? SplitError, .noItems)
        }
        source = receipt([1_000])
        source.lineItems[0].quantity = Int.max
        XCTAssertThrowsError(try SplitCalculator(receipt: source)) {
            XCTAssertEqual($0 as? SplitError, .invalidReceipt)
        }
        source = receipt([-50, 1_000])
        XCTAssertThrowsError(try SplitCalculator(receipt: source))
    }

    func testIncompleteAndInvalidAssignmentsOrTipAreRejected() throws {
        let calculator = try SplitCalculator(receipt: receipt([200]))
        let unit = calculator.units[0]
        XCTAssertThrowsError(try calculator.calculate(participants: [], assignments: [:], extraTip: .amount(0))) {
            XCTAssertEqual($0 as? SplitError, .invalidParticipants)
        }
        XCTAssertThrowsError(try calculator.calculate(participants: [you], assignments: [:], extraTip: .amount(0))) {
            XCTAssertEqual($0 as? SplitError, .unassignedItems)
        }
        XCTAssertThrowsError(try calculator.calculate(participants: [you],
                                                       assignments: [unit.id: [alex.id]], extraTip: .amount(0))) {
            XCTAssertEqual($0 as? SplitError, .invalidAssignments)
        }
        XCTAssertThrowsError(try calculator.calculate(participants: [you],
                                                       assignments: [unit.id: [you.id]], extraTip: .amount(-1))) {
            XCTAssertEqual($0 as? SplitError, .invalidTip)
        }
    }

    func testTipInputRespectsLocaleAndRejectsInvalidText() throws {
        XCTAssertEqual(try SplitCalculator.tipAmount(from: "4.25", locale: Locale(identifier: "en_CA")), 425)
        XCTAssertEqual(try SplitCalculator.tipAmount(from: "4,25", locale: Locale(identifier: "fr_CA")), 425)
        XCTAssertEqual(try SplitCalculator.tipAmount(from: ""), 0)
        for invalid in ["-4", "four", "a4", "4.250", "4e2", "4.2.0"] {
            XCTAssertThrowsError(try SplitCalculator.tipAmount(from: invalid, locale: Locale(identifier: "en_CA")))
        }
    }

    private func receipt(_ items: [Int64], tax: Int64 = 0, tip: Int64 = 0) -> ReceiptRecord {
        let subtotal = items.reduce(0, +)
        return ReceiptRecord(merchant: "Test restaurant", date: Date(), subtotalCents: subtotal,
                             taxCents: tax, tipCents: tip, totalCents: subtotal + tax + tip,
                             category: .dining, extractionMethod: .manual,
                             lineItems: items.enumerated().map { index, cents in
            LineItemRecord(name: "Special", unitPriceCents: cents, totalCents: cents, sortIndex: index)
        })
    }

    private func assertReconciles(_ totals: SplitTotals, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(totals.charges.map(\.subtotalCents).reduce(0, +), totals.subtotalCents, file: file, line: line)
        XCTAssertEqual(totals.charges.map(\.taxCents).reduce(0, +), totals.taxCents, file: file, line: line)
        XCTAssertEqual(totals.charges.map(\.receiptTipCents).reduce(0, +), totals.receiptTipCents, file: file, line: line)
        XCTAssertEqual(totals.charges.map(\.extraTipCents).reduce(0, +), totals.extraTipCents, file: file, line: line)
        XCTAssertEqual(totals.charges.map(\.totalCents).reduce(0, +), totals.totalCents, file: file, line: line)
    }
}
