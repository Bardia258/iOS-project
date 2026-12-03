import SwiftUI

/// "How this AI feature works": the in-app explanation the rubric asks for.
/// Opened from the info button on the review screen.
@MainActor
public struct AIExplanationView: View {
    /// When known, the current model status is shown at the top.
    private let aiAvailability: AIAvailability?

    public init(aiAvailability: AIAvailability? = nil) {
        self.aiAvailability = aiAvailability
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let aiAvailability { statusBanner(aiAvailability) }

                section("From photo to receipt") {
                    StepRow(number: 1, systemImage: "doc.viewfinder", title: "Scan",
                            text: "The camera's document scanner (VisionKit) finds the edges of the receipt and flattens it. You can also pick a photo.")
                    StepRow(number: 2, systemImage: "text.viewfinder", title: "Read the text",
                            text: "Apple's Vision framework recognizes the printed text, line by line, on this iPhone.")
                    StepRow(number: 3, systemImage: "sparkles", title: "Understand it",
                            text: "Apple's on-device Foundation Model, the language model behind Apple Intelligence, reads that text and fills in a fixed form: merchant, date, each item, tax, tip, total and a category. It can only answer in that form and can only pick one of the app's categories.")
                    StepRow(number: 4, systemImage: "function", title: "Check the math",
                            text: "The model copies prices exactly as printed. The app does all the arithmetic itself, in exact cents, and warns you if the items, subtotal, tax, tip and total don't add up.")
                    StepRow(number: 5, systemImage: "checkmark.circle", title: "You review",
                            text: "Nothing is saved until you've checked it. Fix anything that's wrong, then save.")
                }

                section("When AI isn't available") {
                    Text("On iPhones without Apple Intelligence, when it's turned off, or if the model can't handle a receipt, the app uses a rule-based parser and keyword matching instead. The review screen tells you when this happens, and why.")
                }

                section("What it can get wrong") {
                    BulletRow("Faded, crumpled or shadowed receipts can be misread.")
                    BulletRow("Abbreviated item names (\"WW BREAD\") stay abbreviated.")
                    BulletRow("Unusual layouts, items split over two lines, or handwritten tips may be missed.")
                    BulletRow("The category is a best guess from the merchant and items.")
                }

                section("Your privacy") {
                    Label {
                        Text("Everything happens on this iPhone. The photo, the text and the results are never sent to a server, and the AI works without an internet connection.")
                    } icon: {
                        Image(systemName: "lock.shield").foregroundStyle(.green)
                    }
                }

                section("Splitting the bill") {
                    Text("Describe who ordered what. Foundation Models reads your instructions on the device and suggests matches using the people and items you entered.")
                    Text("Similar item names, unclear quantities and words like “we” can lead to missed or incorrect matches. Check each suggestion. You can assign or share items yourself, including when AI is unavailable.")
                    Text("Swift uses exact cents to divide item costs, tax and tip and distribute leftover cents. Receipts, budgets and saved splits are stored locally with Core Data. Split preferences are stored in UserDefaults.")
                }
            }
            .padding()
        }
        .navigationTitle("How this AI feature works")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    @ViewBuilder
    private func statusBanner(_ availability: AIAvailability) -> some View {
        switch availability {
        case .available:
            BannerView(kind: .info, title: "On-device AI is ready", systemImage: "checkmark.seal")
        case .unavailable(let reason):
            BannerView(kind: .warning, title: "On-device AI is unavailable", message: reason,
                       systemImage: "exclamationmark.triangle.fill")
        }
    }
}

@MainActor
private struct StepRow: View {
    let number: Int
    let systemImage: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(number). \(title)").font(.headline)
                Text(text).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private struct BulletRow: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
        }
    }
}

#Preview {
    NavigationStack {
        AIExplanationView(aiAvailability: .unavailable(reason: "Apple Intelligence is turned off in Settings."))
    }
}
