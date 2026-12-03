// Runs the real on-device model. Compiled only with the iOS 26 SDK, and each
// test skips itself when Apple Intelligence is unavailable (older device,
// setting turned off, model still downloading, Intel Mac simulator).
#if canImport(FoundationModels)
import XCTest
@testable import ReceiptKit

final class FoundationModelsExtractorTests: XCTestCase {

    private func availableExtractor() throws -> FoundationModelsExtractor {
        let extractor = FoundationModelsExtractor()
        if case .unavailable(let reason) = extractor.availability {
            throw XCTSkip("Foundation Models unavailable: \(reason)")
        }
        return extractor
    }

    func testExtractsRestaurantReceipt() async throws {
        let extractor = try availableExtractor()
        let record = try XCTUnwrap(SampleData.restaurant)

        let result = await ReceiptExtractionService(aiExtractor: extractor).extract(from: record.rawText)

        XCTAssertEqual(result.method, .ai, result.fallbackReason?.message ?? "")
        XCTAssertEqual(result.draft.totalCents, record.totalCents)
        XCTAssertEqual(result.draft.tipCents, record.tipCents)
        XCTAssertEqual(result.draft.category, .dining)
        XCTAssertEqual(result.draft.lineItems.count, record.lineItems.count)
    }

    func testExtractsGroceryReceipt() async throws {
        let extractor = try availableExtractor()
        let record = try XCTUnwrap(SampleData.grocery)

        let result = await ReceiptExtractionService(aiExtractor: extractor).extract(from: record.rawText)

        XCTAssertEqual(result.method, .ai, result.fallbackReason?.message ?? "")
        XCTAssertEqual(result.draft.totalCents, record.totalCents)
        XCTAssertEqual(result.draft.category, .groceries)
    }

    func testPrewarmThenExtract() async throws {
        let extractor = try availableExtractor()
        extractor.prewarm()
        let output = try await extractor.extract(from: XCTUnwrap(SampleData.coffee).rawText)
        XCTAssertEqual(output.total, 11.18, accuracy: 0.001)
    }
}
#endif
