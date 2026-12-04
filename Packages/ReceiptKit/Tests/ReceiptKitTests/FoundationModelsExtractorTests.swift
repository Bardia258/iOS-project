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

    /// In the simulator, Apple's safety filter (SensitiveContentAnalysisML)
    /// sometimes refuses with "Simulator is not supported" (error 15), for the
    /// grocery text every time on iOS 27.2. That's a simulator limitation, not
    /// our code: the service correctly fell back to the basic parser. Skip
    /// instead of failing, but only in the simulator and only for this error.
    private func skipIfSimulatorSafetyFilterRefused(_ result: ReceiptExtractionResult) throws {
        #if targetEnvironment(simulator)
        if case .modelError(let message) = result.fallbackReason,
           message.contains("SensitiveContentAnalysisML") {
            throw XCTSkip("Simulator-only safety filter error; run on a device to test this receipt. (\(message))")
        }
        #endif
    }

    func testExtractsRestaurantReceipt() async throws {
        let extractor = try availableExtractor()
        let record = try XCTUnwrap(SampleData.restaurant)

        let result = await ReceiptExtractionService(aiExtractor: extractor).extract(from: record.rawText)
        try skipIfSimulatorSafetyFilterRefused(result)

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
        try skipIfSimulatorSafetyFilterRefused(result)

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
