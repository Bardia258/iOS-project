import XCTest
@testable import ReceiptKit

/// End to end on the fallback path: image -> Vision OCR -> basic parser.
/// This is what the demo relies on when the AI model is unavailable.
final class OCRToParserTests: XCTestCase {

    private func parseImage(_ name: String) async throws -> ReceiptDraft {
        let ocr = try await VisionOCRService().recognizeText(in: [TestImages.receipt(name)])
        return BasicReceiptParser().parse(ocr.text)
    }

    private func assertTotals(_ draft: ReceiptDraft, match record: ReceiptRecord?,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        let record = try XCTUnwrap(record, file: file, line: line)
        XCTAssertEqual(draft.lineItems.map(\.totalCents), record.sortedLineItems.map(\.totalCents),
                       draft.rawText, file: file, line: line)
        XCTAssertEqual(draft.subtotalCents, record.subtotalCents, file: file, line: line)
        XCTAssertEqual(draft.taxCents, record.taxCents, file: file, line: line)
        XCTAssertEqual(draft.tipCents, record.tipCents, file: file, line: line)
        XCTAssertEqual(draft.totalCents, record.totalCents, file: file, line: line)
        XCTAssertEqual(KeywordCategorizer().categorize(draft), record.category, file: file, line: line)
    }

    func testGroceryImage() async throws {
        try assertTotals(try await parseImage("receipt-grocery"), match: SampleData.grocery)
    }

    func testRestaurantImage() async throws {
        try assertTotals(try await parseImage("receipt-restaurant"), match: SampleData.restaurant)
    }

    func testTiltedCoffeeImage() async throws {
        try assertTotals(try await parseImage("receipt-coffee"), match: SampleData.coffee)
    }
}
