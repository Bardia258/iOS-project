import CoreGraphics
import Foundation
import Vision

/// Text recognition with Apple's Vision framework, fully on device.
public struct VisionOCRService: OCRService {

    /// Languages Vision should expect, most likely first.
    public var recognitionLanguages: [String]

    public init(recognitionLanguages: [String] = ["en-US", "fr-CA"]) {
        self.recognitionLanguages = recognitionLanguages
    }

    public func recognizeText(in images: [CGImage]) async throws -> OCRResult {
        guard !images.isEmpty else { throw OCRError.noImages }

        var lines: [OCRLine] = []
        for (pageIndex, image) in images.enumerated() {
            let fragments = try await recognizeFragments(in: image)
            lines += OCRLineAssembler.assemble(fragments, pageIndex: pageIndex)
        }

        guard !lines.isEmpty else { throw OCRError.noTextFound }
        return OCRResult(lines: lines, pageCount: images.count)
    }

    /// Runs one `VNRecognizeTextRequest`. Vision's `perform` is synchronous and
    /// slow (hundreds of milliseconds), so it runs on a background queue and we
    /// await the result. This keeps the UI responsive.
    private func recognizeFragments(in image: CGImage) async throws -> [RecognizedFragment] {
        // Vision rejects tiny images. Fail early with a clear error.
        guard image.width >= 32, image.height >= 32 else { throw OCRError.imageUnreadable }

        let languages = recognitionLanguages
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate   // slower, much better on small print
                request.usesLanguageCorrection = true  // fixes "T0TAL" -> "TOTAL"
                request.recognitionLanguages = languages

                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: OCRError.imageUnreadable)
                    return
                }

                let fragments = (request.results ?? []).compactMap { observation -> RecognizedFragment? in
                    guard let best = observation.topCandidates(1).first else { return nil }
                    return RecognizedFragment(
                        text: best.string,
                        confidence: best.confidence,
                        boundingBox: observation.boundingBox
                    )
                }
                continuation.resume(returning: fragments)
            }
        }
    }
}
