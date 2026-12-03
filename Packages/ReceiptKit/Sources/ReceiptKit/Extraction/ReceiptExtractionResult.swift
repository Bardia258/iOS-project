import Foundation

/// Why the basic parser was used instead of the AI model. Shown on the review
/// screen so the user knows to double-check.
public enum FallbackReason: Equatable, Sendable {
    /// The model exists but can't run now (device, setting, download).
    case modelUnavailable(String)
    /// This build of the app has no Foundation Models framework.
    case notSupported
    case inputTooLong
    case guardrailViolation
    case modelReturnedNothing
    case modelError(String)

    public var message: String {
        switch self {
        case .modelUnavailable(let reason):
            "The on-device AI model isn't available: \(reason)"
        case .notSupported:
            "On-device AI isn't supported on this system."
        case .inputTooLong:
            "The receipt was too long for the on-device AI model."
        case .guardrailViolation:
            "The on-device AI model declined to process this text."
        case .modelReturnedNothing:
            "The on-device AI model couldn't find any items or a total."
        case .modelError(let detail):
            "The on-device AI model ran into a problem (\(detail))."
        }
    }
}

/// The first stage of extraction: fields found, before categorizing and validating.
public struct FieldExtraction: Equatable, Sendable {
    public var draft: ReceiptDraft
    public var fallbackReason: FallbackReason?

    public init(draft: ReceiptDraft, fallbackReason: FallbackReason?) {
        self.draft = draft
        self.fallbackReason = fallbackReason
    }
}

/// Everything the review screen needs: the draft, how it was made and what
/// looks wrong.
public struct ReceiptExtractionResult: Equatable, Sendable {
    public var draft: ReceiptDraft
    /// Set when the basic parser was used because AI failed or was unavailable.
    public var fallbackReason: FallbackReason?
    public var issues: [ValidationIssue]

    public init(draft: ReceiptDraft, fallbackReason: FallbackReason? = nil, issues: [ValidationIssue] = []) {
        self.draft = draft
        self.fallbackReason = fallbackReason
        self.issues = issues
    }

    public var method: ExtractionMethod { draft.extractionMethod }

    /// An empty receipt for the user to fill in by hand.
    public static func manual(imageData: Data? = nil, rawText: String = "", now: Date = Date()) -> Self {
        ReceiptExtractionResult(draft: ReceiptDraft(date: now, imageData: imageData, rawText: rawText,
                                                    extractionMethod: .manual))
    }
}
