import CoreGraphics
import XCTest
@testable import ReceiptKit

final class OCRLineAssemblerTests: XCTestCase {

    private func fragment(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat = 0.3,
                          height: CGFloat = 0.04, confidence: Float = 0.9) -> RecognizedFragment {
        RecognizedFragment(text: text, confidence: confidence,
                           boundingBox: CGRect(x: x, y: y, width: width, height: height))
    }

    func testJoinsItemAndPriceOnTheSameRow() {
        let lines = OCRLineAssembler.assemble([
            fragment("1.47", x: 0.8, y: 0.70, width: 0.1, confidence: 0.8),
            fragment("BANANAS", x: 0.1, y: 0.70),
        ], pageIndex: 0)
        XCTAssertEqual(lines.map(\.text), ["BANANAS 1.47"])
        XCTAssertEqual(lines[0].confidence, 0.8, "a merged line keeps the lowest confidence")
        XCTAssertEqual(lines[0].boundingBox.minX, 0.1, accuracy: 0.0001)
        XCTAssertEqual(lines[0].boundingBox.maxX, 0.9, accuracy: 0.0001)
    }

    func testOrdersRowsTopToBottom() {
        // Vision's y axis points up: 0.9 is near the top of the page.
        let lines = OCRLineAssembler.assemble([
            fragment("TOTAL 29.55", x: 0.1, y: 0.20),
            fragment("FRESH VALLEY MARKET", x: 0.1, y: 0.90),
            fragment("BANANAS 1.47", x: 0.1, y: 0.60),
        ], pageIndex: 2)
        XCTAssertEqual(lines.map(\.text), ["FRESH VALLEY MARKET", "BANANAS 1.47", "TOTAL 29.55"])
        XCTAssertTrue(lines.allSatisfy { $0.pageIndex == 2 })
    }

    func testKeepsAdjacentLinesSeparate() {
        // Line spacing just over one text height: must not merge.
        let lines = OCRLineAssembler.assemble([
            fragment("SUBTOTAL 28.71", x: 0.1, y: 0.50),
            fragment("GST 0.35", x: 0.1, y: 0.45),
        ], pageIndex: 0)
        XCTAssertEqual(lines.count, 2)
    }

    func testToleratesSlightTilt() {
        // The price sits a third of a line higher than its label.
        let lines = OCRLineAssembler.assemble([
            fragment("TOTAL", x: 0.1, y: 0.300),
            fragment("11.18", x: 0.8, y: 0.313, width: 0.1),
        ], pageIndex: 0)
        XCTAssertEqual(lines.map(\.text), ["TOTAL 11.18"])
    }

    func testDropsBlankFragments() {
        let lines = OCRLineAssembler.assemble([fragment("  ", x: 0.1, y: 0.5)], pageIndex: 0)
        XCTAssertTrue(lines.isEmpty)
    }
}
