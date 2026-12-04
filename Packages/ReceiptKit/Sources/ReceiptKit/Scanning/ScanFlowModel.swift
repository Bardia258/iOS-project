import CoreGraphics
import Foundation
import Observation

/// Where a new receipt comes from.
public enum ScanSource: Sendable {
    case camera
    case photoLibrary
    case manual
}

/// A failure the scan screen can show, with a way forward.
public enum ScanFailure: Error, Equatable, Sendable {
    /// No camera (simulator) or the scanner isn't supported.
    case cameraUnavailable
    case cameraFailed(String)
    case photoLoadFailed
    case imageUnreadable
    case noTextFound

    init(_ error: OCRError) {
        switch error {
        case .noImages, .imageUnreadable: self = .imageUnreadable
        case .noTextFound: self = .noTextFound
        }
    }

    public var title: String {
        switch self {
        case .cameraUnavailable: "Camera unavailable"
        case .cameraFailed: "Scanning failed"
        case .photoLoadFailed: "Couldn't open photo"
        case .imageUnreadable: "Couldn't read the image"
        case .noTextFound: "No text found"
        }
    }

    public var message: String {
        switch self {
        case .cameraUnavailable:
            "This device can't use the document scanner. Choose a photo of the receipt instead."
        case .cameraFailed(let detail):
            "The camera reported a problem: \(detail)"
        case .photoLoadFailed:
            "That photo couldn't be loaded. Try another one."
        case .imageUnreadable:
            OCRError.imageUnreadable.errorDescription ?? ""
        case .noTextFound:
            OCRError.noTextFound.errorDescription ?? ""
        }
    }
}

/// One step of the scan flow. The processing screen shows the named steps
/// (reading text, extracting, categorizing) with a progress indicator.
public enum ScanStep: Equatable, Sendable {
    case idle
    case capturing
    case readingText
    case extracting
    case categorizing
    case review(ReceiptExtractionResult)
    case failed(ScanFailure)
}

/// State machine for adding a receipt:
///
///     idle -> capturing -> readingText -> extracting -> categorizing -> review
///                    \__________________________________________/
///                                        \-> failed (Retake / Enter Manually)
///
/// Vision and the AI model run off the main actor (inside `OCRService` and
/// `ReceiptExtractionService`); this class only updates state on the main
/// actor, so SwiftUI can observe it safely.
@MainActor
@Observable
public final class ScanFlowModel {
    public private(set) var step: ScanStep = .idle
    /// Drives the full-screen document camera.
    public var isShowingCamera = false
    /// Shown when camera permission is denied, with a link to Settings.
    public var showCameraPermissionAlert = false

    @ObservationIgnored private let ocr: any OCRService
    @ObservationIgnored private let extraction: ReceiptExtractionService
    @ObservationIgnored private let camera: any CameraAccess
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var cameraRequest: UUID?
    /// The last captured image, kept so "Enter Manually" after a failure
    /// still saves the photo with the receipt.
    @ObservationIgnored private var lastImageData: Data?
    /// Every step taken, for tests.
    @ObservationIgnored private(set) var stepLog: [ScanStep] = []

    public init(
        ocr: any OCRService = VisionOCRService(),
        extraction: ReceiptExtractionService = ReceiptExtractionService(),
        camera: any CameraAccess = SystemCameraAccess()
    ) {
        self.ocr = ocr
        self.extraction = extraction
        self.camera = camera
    }

    public var aiAvailability: AIAvailability { extraction.aiAvailability }
    public var isCameraAvailable: Bool { camera.isCameraAvailable }

    /// True while OCR or extraction is running.
    public var isProcessing: Bool {
        switch step {
        case .readingText, .extracting, .categorizing: true
        default: false
        }
    }

    /// Call when the scan screen appears: loads the AI model while the user
    /// is still framing the receipt.
    public func prepare() {
        extraction.prewarm()
    }

    // MARK: - Camera

    public func startCamera() async {
        cancelPendingWork()
        lastImageData = nil
        guard camera.isCameraAvailable else {
            setStep(.failed(.cameraUnavailable))
            return
        }
        let request = UUID()
        cameraRequest = request
        let granted = await camera.requestAccess()
        guard cameraRequest == request, !Task.isCancelled else { return }
        cameraRequest = nil
        if granted {
            setStep(.capturing)
            isShowingCamera = true
        } else {
            showCameraPermissionAlert = true
        }
    }

    public func cameraFinished(_ outcome: DocumentCameraOutcome) {
        isShowingCamera = false
        switch outcome {
        case .scanned(let images):
            process(images: images)
        case .cancelled:
            setStep(.idle)
        case .failed(let message):
            setStep(.failed(.cameraFailed(message)))
        }
    }

    // MARK: - Photo library

    public func processPhoto(data: Data) {
        processPhoto { data }
    }

    func processPhoto(loadData: @escaping @Sendable () async throws -> Data?) {
        start {
            let data = try? await loadData()
            guard !Task.isCancelled else { return }
            guard let data else {
                self.photoLoadFailed()
                return
            }
            // Decoding a large photo is slow, so do it off the main actor.
            let image = await Task.detached(priority: .userInitiated) {
                ImageNormalizer.uprightImage(from: data)
            }.value
            guard !Task.isCancelled else { return }
            guard let image else {
                self.photoLoadFailed()
                return
            }
            await self.run(images: [image])
        }
    }

    public func photoLoadFailed() {
        cancelPendingWork()
        setStep(.failed(.photoLoadFailed))
    }

    // MARK: - Processing

    public func process(images: [CGImage]) {
        start { await self.run(images: images) }
    }

    private func run(images: [CGImage]) async {
        // Encode the JPEG for storage in parallel with OCR.
        async let jpeg = Self.encodeFirstPage(images)

        let recognition: Result<OCRResult, Error>
        do {
            recognition = .success(try await ocr.recognizeText(in: images))
        } catch {
            recognition = .failure(error)
        }
        let imageData = await jpeg
        guard !Task.isCancelled else { return }
        lastImageData = imageData

        let text: String
        switch recognition {
        case .success(let result): text = result.text
        case .failure(let error):
            setStep(.failed((error as? OCRError).map(ScanFailure.init) ?? .imageUnreadable))
            return
        }

        setStep(.extracting)
        let fields = await extraction.extractFields(from: text)
        guard !Task.isCancelled else { return }

        setStep(.categorizing)
        var result = extraction.finish(fields)
        result.draft.imageData = lastImageData
        setStep(.review(result))
    }

    private nonisolated static func encodeFirstPage(_ images: [CGImage]) -> Data? {
        images.first.flatMap { ImageNormalizer.jpegData(from: $0) }
    }

    // MARK: - Recovery

    /// Skip extraction and type the receipt in.
    public func enterManually() {
        cancelPendingWork()
        setStep(.review(.manual(imageData: lastImageData)))
    }

    /// Back to the start, to scan or pick again.
    public func retake() {
        cancelPendingWork()
        lastImageData = nil
        setStep(.idle)
    }

    public func cancel() {
        cancelPendingWork()
        lastImageData = nil
        isShowingCamera = false
        setStep(.idle)
    }

    // MARK: - Helpers

    private func start(_ operation: @escaping @MainActor () async -> Void) {
        cancelPendingWork()
        lastImageData = nil
        setStep(.readingText)
        task = Task {
            guard !Task.isCancelled else { return }
            await operation()
        }
    }

    private func cancelPendingWork() {
        cameraRequest = nil
        task?.cancel()
    }

    private func setStep(_ newStep: ScanStep) {
        step = newStep
        stepLog.append(newStep)
    }

    /// Waits for the current processing task (tests only).
    func waitUntilIdle() async {
        await task?.value
    }
}
