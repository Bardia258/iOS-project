import CoreGraphics
import XCTest
@testable import ReceiptKit

struct FakeOCR: OCRService {
    var result: Result<String, OCRError>

    func recognizeText(in images: [CGImage]) async throws -> OCRResult {
        let text = try result.get()
        let lines = text.components(separatedBy: "\n").map {
            OCRLine(text: $0, confidence: 1, boundingBox: .zero, pageIndex: 0)
        }
        return OCRResult(lines: lines, pageCount: images.count)
    }
}

private actor DelayedResult<Value: Sendable> {
    private var result: CheckedContinuation<Value, Never>?
    private var started: CheckedContinuation<Void, Never>?

    func load() async -> Value {
        await withCheckedContinuation { continuation in
            result = continuation
            started?.resume()
            started = nil
        }
    }

    func waitUntilStarted() async {
        if result == nil {
            await withCheckedContinuation { started = $0 }
        }
    }

    func finish(with value: Value) {
        result?.resume(returning: value)
        result = nil
    }
}

private struct DelayedOCR: OCRService {
    let response: DelayedResult<Result<OCRResult, OCRError>>

    func recognizeText(in images: [CGImage]) async throws -> OCRResult {
        try await response.load().get()
    }
}

@MainActor
final class FakeCamera: CameraAccess {
    var isCameraAvailable: Bool
    var granted: Bool

    init(available: Bool = true, granted: Bool = true) {
        self.isCameraAvailable = available
        self.granted = granted
    }

    func requestAccess() async -> Bool { granted }
}

final class ScanFlowModelTests: XCTestCase {
    private var receiptImage: CGImage { TestImages.blank(width: 100, height: 100) }

    @MainActor
    private func model(ocr: Result<String, OCRError> = .success(SampleData.coffee?.rawText ?? ""),
                       ai: (any AIReceiptExtractor)? = nil,
                       camera: FakeCamera = FakeCamera()) -> ScanFlowModel {
        ScanFlowModel(ocr: FakeOCR(result: ocr),
                      extraction: ReceiptExtractionService(aiExtractor: ai),
                      camera: camera)
    }

    @MainActor
    func testGoesThroughEachStepToReview() async throws {
        let flow = model()
        flow.process(images: [receiptImage])
        await flow.waitUntilIdle()

        let steps = flow.stepLog.map { step -> String in
            switch step {
            case .readingText: "reading"
            case .extracting: "extracting"
            case .categorizing: "categorizing"
            case .review: "review"
            default: "other"
            }
        }
        XCTAssertEqual(steps, ["reading", "extracting", "categorizing", "review"])

        guard case .review(let result) = flow.step else { return XCTFail("expected review") }
        XCTAssertEqual(result.draft.totalCents, 1118)
        XCTAssertEqual(result.draft.category, .dining)
        XCTAssertEqual(result.method, .basic)
        XCTAssertEqual(result.fallbackReason, .notSupported)
        XCTAssertNotNil(result.draft.imageData, "the scanned image is kept for saving")
    }

    @MainActor
    func testUsesAIWhenAvailable() async {
        let flow = model(ocr: .success(SampleData.restaurant?.rawText ?? ""),
                         ai: FakeAIExtractor(result: .success(FakeAIExtractor.restaurantOutput)))
        flow.process(images: [receiptImage])
        await flow.waitUntilIdle()
        guard case .review(let result) = flow.step else { return XCTFail("expected review") }
        XCTAssertEqual(result.method, .ai)
        XCTAssertNil(result.fallbackReason)
    }

    @MainActor
    func testOCRFailureOffersRecovery() async {
        let flow = model(ocr: .failure(.noTextFound))
        flow.process(images: [receiptImage])
        await flow.waitUntilIdle()
        XCTAssertEqual(flow.step, .failed(.noTextFound))

        flow.enterManually()
        guard case .review(let result) = flow.step else { return XCTFail("expected review") }
        XCTAssertEqual(result.method, .manual)
        XCTAssertNotNil(result.draft.imageData, "manual entry keeps the photo")

        flow.retake()
        XCTAssertEqual(flow.step, .idle)
    }

    @MainActor
    func testCancelledOCRFailureDoesNotReplaceIdleStateOrRestoreOldPhoto() async {
        let response = DelayedResult<Result<OCRResult, OCRError>>()
        let flow = ScanFlowModel(ocr: DelayedOCR(response: response))
        flow.process(images: [receiptImage])
        await response.waitUntilStarted()
        flow.cancel()
        await response.finish(with: .failure(.noTextFound))
        await flow.waitUntilIdle()

        XCTAssertEqual(flow.step, .idle)
        flow.enterManually()
        guard case .review(let result) = flow.step else { return XCTFail("Expected manual review") }
        XCTAssertNil(result.draft.imageData)
    }

    @MainActor
    func testLatePhotoFailureDoesNotReplaceManualReview() async {
        let response = DelayedResult<Data?>()
        let flow = model()
        flow.processPhoto { await response.load() }
        await response.waitUntilStarted()
        flow.enterManually()
        let manualReview = flow.step
        await response.finish(with: nil)
        await flow.waitUntilIdle()

        XCTAssertEqual(flow.step, manualReview)
    }

    @MainActor
    func testCameraUnavailableFails() async {
        let flow = model(camera: FakeCamera(available: false))
        await flow.startCamera()
        XCTAssertEqual(flow.step, .failed(.cameraUnavailable))
        XCTAssertFalse(flow.isShowingCamera)
    }

    @MainActor
    func testCameraPermissionDeniedShowsAlert() async {
        let flow = model(camera: FakeCamera(granted: false))
        await flow.startCamera()
        XCTAssertTrue(flow.showCameraPermissionAlert)
        XCTAssertEqual(flow.step, .idle)
    }

    @MainActor
    func testCameraGrantedThenCancelled() async {
        let flow = model()
        await flow.startCamera()
        XCTAssertEqual(flow.step, .capturing)
        XCTAssertTrue(flow.isShowingCamera)

        flow.cameraFinished(.cancelled)
        XCTAssertEqual(flow.step, .idle)
        XCTAssertFalse(flow.isShowingCamera)
    }

    @MainActor
    func testCameraErrorFails() {
        let flow = model()
        flow.cameraFinished(.failed("Hardware busy"))
        XCTAssertEqual(flow.step, .failed(.cameraFailed("Hardware busy")))
    }

    @MainActor
    func testCameraScanIsProcessed() async {
        let flow = model()
        flow.cameraFinished(.scanned([receiptImage]))
        await flow.waitUntilIdle()
        guard case .review = flow.step else { return XCTFail("expected review") }
    }

    @MainActor
    func testPhotoDataIsDecodedAndProcessed() async throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "receipt-coffee", withExtension: "png"))
        let flow = model()
        flow.processPhoto(data: try Data(contentsOf: url))
        await flow.waitUntilIdle()
        guard case .review = flow.step else { return XCTFail("expected review, got \(flow.step)") }
    }

    @MainActor
    func testUnreadablePhotoFails() async {
        let flow = model()
        flow.processPhoto(data: Data("not an image".utf8))
        await flow.waitUntilIdle()
        XCTAssertEqual(flow.step, .failed(.photoLoadFailed))
    }

    @MainActor
    func testFailureMessagesAreNotEmpty() {
        let failures: [ScanFailure] = [.cameraUnavailable, .cameraFailed("x"), .photoLoadFailed, .imageUnreadable, .noTextFound]
        for failure in failures {
            XCTAssertFalse(failure.title.isEmpty)
            XCTAssertFalse(failure.message.isEmpty)
        }
    }
}

final class ImageNormalizerTests: XCTestCase {
    @MainActor
    func testDecodesAndDownscales() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "receipt-grocery", withExtension: "png"))
        let data = try Data(contentsOf: url)
        let full = try XCTUnwrap(ImageNormalizer.uprightImage(from: data))
        XCTAssertEqual(full.width, 640)

        let small = try XCTUnwrap(ImageNormalizer.uprightImage(from: data, maxPixelSize: 200))
        XCTAssertLessThanOrEqual(max(small.width, small.height), 200)
    }

    @MainActor
    func testRejectsNonImageData() {
        XCTAssertNil(ImageNormalizer.uprightImage(from: Data("hello".utf8)))
        XCTAssertNil(ImageNormalizer.uprightImage(from: Data()))
    }

    @MainActor
    func testEncodesJPEG() throws {
        let jpeg = try XCTUnwrap(ImageNormalizer.jpegData(from: TestImages.blank(width: 50, height: 50)))
        XCTAssertEqual(Array(jpeg.prefix(2)), [0xFF, 0xD8], "JPEG magic number")
    }
}
