import XCTest
@testable import ReceiptKit

/// A stand-in for the AI model, so every fallback path can be tested on any machine.
struct FakeAIExtractor: AIReceiptExtractor {
    var availability: AIAvailability = .available
    var result: Result<ModelReceiptOutput, AIExtractionError>

    func prewarm() {}

    func extract(from text: String) async throws -> ModelReceiptOutput {
        try result.get()
    }

    /// What a well-behaved model would return for the restaurant sample.
    static let restaurantOutput = ModelReceiptOutput(
        merchant: "Harbourview Bistro",
        dateText: "2026-11-21 7:30 PM",
        items: [
            .init(name: "Classic Burger", quantity: 1, unitPrice: 18.50, lineTotal: 18.50),
            .init(name: "Fish Tacos", quantity: 1, unitPrice: 16.00, lineTotal: 16.00),
            .init(name: "Truffle Fries", quantity: 1, unitPrice: 9.00, lineTotal: 9.00),
            .init(name: "Lemonade", quantity: 2, unitPrice: 4.50, lineTotal: 9.00),
        ],
        subtotal: 52.50, taxes: [2.62], tip: 9.45, total: 64.57, category: .dining
    )
}

final class ReceiptExtractionServiceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var restaurantText: String { SampleData.restaurant?.rawText ?? "" }

    private func service(_ ai: (any AIReceiptExtractor)?) -> ReceiptExtractionService {
        ReceiptExtractionService(aiExtractor: ai)
    }

    // MARK: - AI path

    func testUsesModelWhenAvailable() async throws {
        let result = await service(FakeAIExtractor(result: .success(FakeAIExtractor.restaurantOutput)))
            .extract(from: restaurantText, now: now)
        let expected = try XCTUnwrap(SampleData.restaurant)

        XCTAssertEqual(result.method, .ai)
        XCTAssertNil(result.fallbackReason)
        XCTAssertEqual(result.issues, [])
        XCTAssertEqual(result.draft.totalCents, expected.totalCents)
        XCTAssertEqual(result.draft.taxCents, expected.taxCents)
        XCTAssertEqual(result.draft.lineItems.map(\.totalCents), expected.sortedLineItems.map(\.totalCents))
        XCTAssertEqual(result.draft.category, .dining)
        XCTAssertEqual(result.draft.rawText, restaurantText)
    }

    func testModelOutputIsValidatedToo() async {
        var output = FakeAIExtractor.restaurantOutput
        output.total = 70.00 // the model misread the total
        let result = await service(FakeAIExtractor(result: .success(output))).extract(from: restaurantText, now: now)
        XCTAssertEqual(result.method, .ai)
        XCTAssertEqual(result.issues, [.totalDoesNotAddUp(expectedCents: 6457, totalCents: 7000)])
    }

    func testOtherCategoryFromModelIsImprovedWithKeywords() async {
        var output = FakeAIExtractor.restaurantOutput
        output.category = .other
        let result = await service(FakeAIExtractor(result: .success(output))).extract(from: restaurantText, now: now)
        XCTAssertEqual(result.draft.category, .dining)
    }

    // MARK: - Fallback paths: each one must produce the basic parser's result

    private func assertFallsBack(_ ai: (any AIReceiptExtractor)?, reason: FallbackReason,
                                 file: StaticString = #filePath, line: UInt = #line) async throws {
        let result = await service(ai).extract(from: restaurantText, now: now)
        let expected = try XCTUnwrap(SampleData.restaurant)
        XCTAssertEqual(result.method, .basic, file: file, line: line)
        XCTAssertEqual(result.fallbackReason, reason, file: file, line: line)
        XCTAssertEqual(result.draft.totalCents, expected.totalCents, file: file, line: line)
        XCTAssertEqual(result.draft.category, .dining, file: file, line: line)
        XCTAssertEqual(result.issues, [], file: file, line: line)
        XCTAssertFalse(reason.message.isEmpty, file: file, line: line)
    }

    func testFallsBackWithoutFramework() async throws {
        try await assertFallsBack(nil, reason: .notSupported)
    }

    func testFallsBackWhenModelUnavailable() async throws {
        let ai = FakeAIExtractor(availability: .unavailable(reason: "Apple Intelligence is turned off."),
                                 result: .success(FakeAIExtractor.restaurantOutput))
        try await assertFallsBack(ai, reason: .modelUnavailable("Apple Intelligence is turned off."))
    }

    func testFallsBackWhenContextWindowExceeded() async throws {
        try await assertFallsBack(FakeAIExtractor(result: .failure(.contextWindowExceeded)), reason: .inputTooLong)
    }

    func testFallsBackOnGuardrailViolation() async throws {
        try await assertFallsBack(FakeAIExtractor(result: .failure(.guardrailViolation)), reason: .guardrailViolation)
    }

    func testFallsBackOnOtherErrors() async throws {
        try await assertFallsBack(FakeAIExtractor(result: .failure(.failed("boom"))), reason: .modelError("boom"))
    }

    func testFallsBackWhenModelReturnsNothing() async throws {
        let empty = ModelReceiptOutput(merchant: "", dateText: "", items: [], subtotal: 0, taxes: [],
                                       tip: 0, total: 0, category: .other)
        try await assertFallsBack(FakeAIExtractor(result: .success(empty)), reason: .modelReturnedNothing)
    }

    #if !canImport(FoundationModels)
    /// On SDKs without Foundation Models the default service has no AI extractor.
    func testDefaultServiceHasNoAIWithoutFramework() {
        XCTAssertNil(ReceiptExtractionService.defaultAIExtractor())
        XCTAssertEqual(ReceiptExtractionService().aiAvailability,
                       .unavailable(reason: FallbackReason.notSupported.message))
    }
    #endif

    // MARK: - Input capping

    func testShortInputIsUnchanged() {
        XCTAssertEqual(ReceiptExtractionService.prepareInput("TOTAL 1.00"), "TOTAL 1.00")
    }

    func testLongInputKeepsStartAndEnd() {
        let text = "MERCHANT\n" + String(repeating: "ITEM 1.00\n", count: 600) + "TOTAL 600.00"
        let prepared = ReceiptExtractionService.prepareInput(text)
        XCTAssertLessThanOrEqual(prepared.count, ReceiptExtractionService.maxInputCharacters)
        XCTAssertTrue(prepared.hasPrefix("MERCHANT"))
        XCTAssertTrue(prepared.hasSuffix("TOTAL 600.00"))
    }
}

final class ModelOutputConverterTests: XCTestCase {
    private let converter = ModelOutputConverter()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func output(items: [ModelReceiptOutput.Item] = [], subtotal: Double = 0, taxes: [Double] = [],
                        tip: Double = 0, total: Double = 0, dateText: String = "") -> ModelReceiptOutput {
        ModelReceiptOutput(merchant: " Shop ", dateText: dateText, items: items, subtotal: subtotal,
                           taxes: taxes, tip: tip, total: total, category: .shopping)
    }

    func testConvertsPricesToCentsWithoutFloatingPointErrors() throws {
        let draft = try converter.draft(from: output(
            items: [.init(name: "A", quantity: 1, unitPrice: 0.1, lineTotal: 0.1),
                    .init(name: "B", quantity: 1, unitPrice: 0.2, lineTotal: 0.2)],
            subtotal: 0.3, taxes: [0.02, 0.01], total: 0.33), rawText: "", now: now)
        XCTAssertEqual(draft.lineItems.map(\.totalCents), [10, 20])
        XCTAssertEqual(draft.subtotalCents, 30)
        XCTAssertEqual(draft.taxCents, 3, "taxes are summed in Swift")
        XCTAssertEqual(draft.totalCents, 33)
        XCTAssertEqual(draft.merchant, "Shop")
        XCTAssertEqual(draft.extractionMethod, .ai)
    }

    func testFillsMissingUnitPriceOrLineTotal() throws {
        let draft = try converter.draft(from: output(items: [
            .init(name: "Bagel", quantity: 3, unitPrice: 1.50, lineTotal: 0),
            .init(name: "Cookie", quantity: 2, unitPrice: 0, lineTotal: 3.00),
            .init(name: "Zero qty", quantity: 0, unitPrice: 1.00, lineTotal: 1.00),
            .init(name: "  ", quantity: 1, unitPrice: 1.00, lineTotal: 1.00),
        ]), rawText: "", now: now)
        XCTAssertEqual(draft.lineItems.map(\.name), ["Bagel", "Cookie", "Zero qty"])
        XCTAssertEqual(draft.lineItems.map(\.totalCents), [450, 300, 100])
        XCTAssertEqual(draft.lineItems.map(\.unitPriceCents), [150, 150, 100])
        XCTAssertEqual(draft.lineItems.map(\.quantity), [3, 2, 1])
        XCTAssertEqual(draft.subtotalCents, 850, "missing subtotal = item sum")
        XCTAssertEqual(draft.totalCents, 850, "missing total = subtotal + tax + tip")
    }

    func testDateFallsBackToRawTextThenNow() throws {
        let fromRaw = try converter.draft(from: output(total: 1, dateText: "unknown"),
                                          rawText: "SHOP\n2026-01-31\nTOTAL 1.00", now: now)
        XCTAssertEqual(Calendar.current.component(.day, from: fromRaw.date), 31)

        let fromNow = try converter.draft(from: output(total: 1), rawText: "", now: now)
        XCTAssertEqual(fromNow.date, now)
    }

    func testEmptyOutputThrows() {
        XCTAssertThrowsError(try converter.draft(from: output(), rawText: "", now: now)) {
            XCTAssertEqual($0 as? AIExtractionError, .emptyResult)
        }
    }

    func testOversizedInferredLineTotalThrows() {
        let amount = output(items: [.init(name: "Item", quantity: Int.max, unitPrice: 12.50, lineTotal: 0)])
        XCTAssertThrowsError(try converter.draft(from: amount, rawText: "", now: now))
    }
}
