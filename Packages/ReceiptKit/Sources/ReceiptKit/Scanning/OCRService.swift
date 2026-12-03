import CoreGraphics

/// Turns receipt images into text. A protocol so the scan flow can be tested
/// with a fake, and so the Vision implementation can be swapped later.
public protocol OCRService: Sendable {
    /// Recognizes text on every page, in order.
    /// - Throws: `OCRError`.
    func recognizeText(in images: [CGImage]) async throws -> OCRResult
}
