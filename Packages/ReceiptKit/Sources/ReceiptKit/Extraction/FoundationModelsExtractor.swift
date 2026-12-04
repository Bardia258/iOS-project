// Apple Foundation Models (iOS 26+): the on-device large language model
// behind Apple Intelligence. Everything here is inside `#if canImport` so the
// rest of the package still builds with SDKs that don't have the framework.
//
// NOTE: written against the iOS 26 SDK documentation but not yet compiled
// (the development Mac had only Xcode 15.4). Build with Xcode 26 and check.
#if canImport(FoundationModels)
import Foundation
import FoundationModels

// MARK: - Generable types (the shape the model must answer in)

/// Guided generation: the model's answer is constrained to exactly this
/// structure, so we always get valid, typed data back rather than free text.
@Generable(description: "Data extracted from a store or restaurant receipt")
struct GeneratedReceipt {
    @Guide(description: "Business name as printed near the top of the receipt")
    var merchant: String

    @Guide(description: "Purchase date exactly as printed, for example 11/14/2026 or Nov 28, 2026. Empty if no date is printed.")
    var dateText: String

    @Guide(description: "Every purchased item in printed order. Do not include subtotal, tax, tip, total, discounts summaries or payment lines.")
    var items: [GeneratedLineItem]

    @Guide(description: "Subtotal exactly as printed, as a decimal number such as 28.71. 0 if not printed.")
    var subtotal: Double

    @Guide(description: "Each tax amount exactly as printed (GST, PST, HST, sales tax), one entry per tax line. Empty if none.")
    var taxes: [Double]

    @Guide(description: "Tip or gratuity exactly as printed, 0 if none.")
    var tip: Double

    @Guide(description: "Final total exactly as printed, as a decimal number.")
    var total: Double

    @Guide(description: "The spending category that best fits this merchant and its items")
    var category: GeneratedCategory
}

@Generable(description: "One purchased item on a receipt")
struct GeneratedLineItem {
    @Guide(description: "Item name as printed, without the quantity or price")
    var name: String

    @Guide(description: "How many were bought, 1 if not printed")
    var quantity: Int

    @Guide(description: "Price of one unit exactly as printed, 0 if only the line total is printed")
    var unitPrice: Double

    @Guide(description: "Price for the whole line exactly as printed")
    var lineTotal: Double
}

/// The model can only pick one of these, so it can never invent a category.
@Generable
enum GeneratedCategory {
    case groceries, dining, transport, shopping, entertainment, health, utilities, other

    var category: ReceiptCategory {
        switch self {
        case .groceries: .groceries
        case .dining: .dining
        case .transport: .transport
        case .shopping: .shopping
        case .entertainment: .entertainment
        case .health: .health
        case .utilities: .utilities
        case .other: .other
        }
    }
}

extension GeneratedReceipt {
    var output: ModelReceiptOutput {
        ModelReceiptOutput(
            merchant: merchant,
            dateText: dateText,
            items: items.map {
                .init(name: $0.name, quantity: $0.quantity, unitPrice: $0.unitPrice, lineTotal: $0.lineTotal)
            },
            subtotal: subtotal,
            taxes: taxes,
            tip: tip,
            total: total,
            category: category.category
        )
    }
}

// MARK: - Extractor

/// Runs the on-device model. `@unchecked Sendable` is safe because the only
/// mutable state (the pre-warmed session) is guarded by a lock.
public final class FoundationModelsExtractor: AIReceiptExtractor, @unchecked Sendable {
    private let model: SystemLanguageModel
    private let lock = NSLock()
    /// A session created by `prewarm()`, used once by the next extraction.
    /// Each extraction gets a fresh session so earlier receipts never fill
    /// up the context window.
    private var warmSession: LanguageModelSession?

    public init() {
        self.model = .default
    }

    public var availability: AIAvailability {
        switch model.availability {
        case .available:
            return .available
        case .unavailable(.deviceNotEligible):
            return .unavailable(reason: "This device doesn't support Apple Intelligence.")
        case .unavailable(.appleIntelligenceNotEnabled):
            return .unavailable(reason: "Apple Intelligence is turned off in Settings.")
        case .unavailable(.modelNotReady):
            return .unavailable(reason: "The model is still downloading. Try again later.")
        case .unavailable:
            return .unavailable(reason: "The on-device model is unavailable.")
        @unknown default:
            return .unavailable(reason: "The on-device model is unavailable.")
        }
    }

    public func prewarm() {
        guard case .available = model.availability else { return }
        let session = makeSession()
        session.prewarm()
        lock.withLock { warmSession = session }
    }

    public func extract(from text: String) async throws -> ModelReceiptOutput {
        if case .unavailable(let reason) = availability {
            throw AIExtractionError.unavailable(reason)
        }
        let session = takeWarmSession() ?? makeSession()

        do {
            let response = try await session.respond(
                to: "Extract the receipt data from this receipt text:\n\n\(text)",
                generating: GeneratedReceipt.self,
                // Greedy sampling: always the most likely answer, so the same
                // receipt gives the same result every time.
                options: GenerationOptions(samplingMode: .greedy)
            )
            return response.content.output
        } catch let error as LanguageModelSession.GenerationError {
            switch error {
            case .exceededContextWindowSize:
                throw AIExtractionError.contextWindowExceeded
            case .guardrailViolation:
                throw AIExtractionError.guardrailViolation
            default:
                throw AIExtractionError.failed(error.localizedDescription)
            }
        } catch {
            throw AIExtractionError.failed(error.localizedDescription)
        }
    }

    private func makeSession() -> LanguageModelSession {
        LanguageModelSession(model: model, instructions: """
            You extract data from receipt text produced by OCR. \
            Use only values that appear in the text; never invent items or amounts. \
            Copy every price exactly as printed, as a decimal number, and do not calculate anything. \
            If a value is not printed, use 0 (or an empty list or empty text).
            """)
    }

    private func takeWarmSession() -> LanguageModelSession? {
        lock.withLock {
            defer { warmSession = nil }
            return warmSession
        }
    }
}
#endif
