import CoreGraphics
import Foundation

/// One line of recognized text.
public struct OCRLine: Equatable, Sendable {
    public var text: String
    /// Vision's confidence, 0...1. For a line merged from several fragments,
    /// this is the lowest fragment confidence.
    public var confidence: Float
    /// Position on the page in Vision's normalized coordinates
    /// (0...1, origin at the bottom left).
    public var boundingBox: CGRect
    /// Which scanned page the line came from (0-based).
    public var pageIndex: Int

    public init(text: String, confidence: Float, boundingBox: CGRect, pageIndex: Int) {
        self.text = text
        self.confidence = confidence
        self.boundingBox = boundingBox
        self.pageIndex = pageIndex
    }
}

/// Everything OCR found, ordered top to bottom, page by page.
public struct OCRResult: Equatable, Sendable {
    public var lines: [OCRLine]
    public var pageCount: Int

    public init(lines: [OCRLine], pageCount: Int) {
        self.lines = lines
        self.pageCount = pageCount
    }

    /// All lines joined with newlines: the input to the parsers.
    public var text: String {
        lines.map(\.text).joined(separator: "\n")
    }
}

/// Why text recognition failed. Each case has a message the UI can show.
public enum OCRError: Error, Equatable, LocalizedError {
    /// No images were passed in.
    case noImages
    /// Vision could not read the image (corrupt, empty or too small).
    case imageUnreadable
    /// The image was read, but contains no text.
    case noTextFound

    public var errorDescription: String? {
        switch self {
        case .noImages:
            "No receipt image was captured."
        case .imageUnreadable:
            "The image couldn't be read. Try taking the photo again."
        case .noTextFound:
            "No text was found. Make sure the whole receipt is in frame, flat and well lit."
        }
    }
}
