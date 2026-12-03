import Foundation

/// Turns OCR text into a reviewed-ready receipt:
///
/// 1. If the on-device model is available, ask it to extract the fields.
/// 2. If it is unavailable or fails for any reason (input too long, guardrail,
///    empty answer, other error), use `BasicReceiptParser` instead and record why.
/// 3. Pick a category (the model's choice, or keywords).
/// 4. Run `ReceiptValidator` either way.
///
/// The two stages are separate methods so the scan screen can show
/// "Extracting" and "Categorizing" as distinct steps.
public struct ReceiptExtractionService: Sendable {
    public var aiExtractor: (any AIReceiptExtractor)?
    public var parser: BasicReceiptParser
    public var converter: ModelOutputConverter
    public var categorizer: KeywordCategorizer
    public var validator: ReceiptValidator

    /// The model's context window is about 4,096 tokens, shared by the
    /// instructions, the receipt text and the answer. 3,000 characters of
    /// receipt text leaves room for the rest.
    public static let maxInputCharacters = 3_000

    public init(
        aiExtractor: (any AIReceiptExtractor)? = ReceiptExtractionService.defaultAIExtractor(),
        parser: BasicReceiptParser = BasicReceiptParser(),
        converter: ModelOutputConverter = ModelOutputConverter(),
        categorizer: KeywordCategorizer = KeywordCategorizer(),
        validator: ReceiptValidator = ReceiptValidator()
    ) {
        self.aiExtractor = aiExtractor
        self.parser = parser
        self.converter = converter
        self.categorizer = categorizer
        self.validator = validator
    }

    /// The Foundation Models extractor when this build has the framework.
    public static func defaultAIExtractor() -> (any AIReceiptExtractor)? {
        #if canImport(FoundationModels)
        return FoundationModelsExtractor()
        #else
        return nil
        #endif
    }

    public var aiAvailability: AIAvailability {
        aiExtractor?.availability ?? .unavailable(reason: FallbackReason.notSupported.message)
    }

    /// Call when the scan flow opens, so the model is loaded by the time OCR finishes.
    public func prewarm() {
        aiExtractor?.prewarm()
    }

    // MARK: - Stage 1: fields

    public func extractFields(from text: String, now: Date = Date()) async -> FieldExtraction {
        guard let aiExtractor else {
            return basic(text, now: now, reason: .notSupported)
        }
        if case .unavailable(let reason) = aiExtractor.availability {
            return basic(text, now: now, reason: .modelUnavailable(reason))
        }

        do {
            let output = try await aiExtractor.extract(from: Self.prepareInput(text))
            let draft = try converter.draft(from: output, rawText: text, now: now)
            return FieldExtraction(draft: draft, fallbackReason: nil)
        } catch let error as AIExtractionError {
            return basic(text, now: now, reason: Self.reason(for: error))
        } catch {
            return basic(text, now: now, reason: .modelError(error.localizedDescription))
        }
    }

    private func basic(_ text: String, now: Date, reason: FallbackReason) -> FieldExtraction {
        FieldExtraction(draft: parser.parse(text, fallbackDate: now), fallbackReason: reason)
    }

    static func reason(for error: AIExtractionError) -> FallbackReason {
        switch error {
        case .unavailable(let reason): .modelUnavailable(reason)
        case .contextWindowExceeded: .inputTooLong
        case .guardrailViolation: .guardrailViolation
        case .emptyResult: .modelReturnedNothing
        case .failed(let detail): .modelError(detail)
        }
    }

    /// Caps the text sent to the model. Long receipts keep their start
    /// (merchant, date, first items) and their end (subtotal, tax, total),
    /// since those matter most; the middle is dropped.
    static func prepareInput(_ text: String, limit: Int = maxInputCharacters) -> String {
        guard text.count > limit else { return text }
        let marker = "\n…\n"
        let tailCount = limit / 3
        let headCount = limit - tailCount - marker.count
        return String(text.prefix(headCount)) + marker + String(text.suffix(tailCount))
    }

    // MARK: - Stage 2: category and validation

    public func finish(_ fields: FieldExtraction) -> ReceiptExtractionResult {
        var draft = fields.draft
        // Trust the model's category unless it gave up with "other".
        if draft.extractionMethod != .ai || draft.category == .other {
            draft.category = categorizer.categorize(draft)
        }
        return ReceiptExtractionResult(draft: draft, fallbackReason: fields.fallbackReason,
                                       issues: validator.validate(draft))
    }

    /// Both stages in one call.
    public func extract(from text: String, now: Date = Date()) async -> ReceiptExtractionResult {
        finish(await extractFields(from: text, now: now))
    }
}
