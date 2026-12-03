import XCTest
@testable import ReceiptKit

/// Integration tests: run real Vision text recognition on the sample images.
final class VisionOCRServiceTests: XCTestCase {
    private let ocr = VisionOCRService()

    func testFindsTotalLineOnGroceryReceipt() async throws {
        let result = try await ocr.recognizeText(in: [TestImages.receipt("receipt-grocery")])
        XCTAssertEqual(result.pageCount, 1)
        XCTAssertTrue(result.lines.contains { $0.text.uppercased().hasPrefix("TOTAL") && $0.text.contains("29.55") },
                      result.text)
        XCTAssertTrue(result.text.uppercased().contains("FRESH VALLEY MARKET"), result.text)
    }

    func testJoinsRightAlignedPricesOntoTheirItems() async throws {
        let result = try await ocr.recognizeText(in: [TestImages.receipt("receipt-restaurant")])
        XCTAssertTrue(result.lines.contains { $0.text.uppercased().contains("CLASSIC BURGER") && $0.text.contains("18.50") },
                      result.text)
        XCTAssertTrue(result.lines.contains { $0.text.uppercased().hasPrefix("TOTAL") && $0.text.contains("64.57") },
                      result.text)
    }

    func testHandlesSlightlyTiltedReceipt() async throws {
        let result = try await ocr.recognizeText(in: [TestImages.receipt("receipt-coffee")])
        XCTAssertTrue(result.lines.contains { $0.text.uppercased().hasPrefix("TOTAL") && $0.text.contains("11.18") },
                      result.text)
    }

    func testOrdersLinesAcrossPages() async throws {
        let result = try await ocr.recognizeText(in: [
            TestImages.receipt("receipt-coffee"), TestImages.receipt("receipt-grocery"),
        ])
        XCTAssertEqual(result.pageCount, 2)
        let firstGrocery = try XCTUnwrap(result.lines.firstIndex { $0.pageIndex == 1 })
        XCTAssertTrue(result.lines[..<firstGrocery].allSatisfy { $0.pageIndex == 0 })
        XCTAssertTrue(result.lines[0].text.uppercased().contains("NORTHSHORE"), result.text)
    }

    func testNoImagesThrows() async {
        do {
            _ = try await ocr.recognizeText(in: [])
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? OCRError, .noImages)
        }
    }

    func testTinyImageIsUnreadable() async {
        do {
            _ = try await ocr.recognizeText(in: [TestImages.blank(width: 4, height: 4)])
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? OCRError, .imageUnreadable)
        }
    }

    func testBlankImageHasNoText() async {
        do {
            _ = try await ocr.recognizeText(in: [TestImages.blank(width: 600, height: 800)])
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? OCRError, .noTextFound)
        }
    }
}
