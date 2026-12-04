import SwiftUI

/// Review and correct an extracted (or manually entered) receipt before saving.
/// Also used to edit a saved receipt.
@MainActor
public struct ReceiptReviewView: View {
    private enum AmountField: Hashable {
        case subtotal, tax, tip, total, item(UUID)
    }

    private let result: ReceiptExtractionResult
    private let title: String
    private let aiAvailability: AIAvailability?
    private let showsExtractionBanner: Bool
    private let persist: @MainActor (ReceiptRecord) async throws -> Void
    private let onCancel: () -> Void

    @State private var draft: ReceiptDraft
    @State private var isShowingExplanation = false
    @State private var isConfirmingDiscard = false
    @State private var isSaving = false
    @State private var saveError: String?
    @State private var invalidAmounts: [AmountField: String] = [:]

    private let validator = ReceiptValidator()

    public init(result: ReceiptExtractionResult,
                title: String = "Review Receipt",
                aiAvailability: AIAvailability? = nil,
                showsExtractionBanner: Bool = true,
                onSave: @escaping @MainActor (ReceiptRecord) -> Void,
                onCancel: @escaping () -> Void) {
        self.init(result: result, title: title, aiAvailability: aiAvailability,
                  showsExtractionBanner: showsExtractionBanner, persist: { onSave($0) }, onCancel: onCancel)
    }

    init(result: ReceiptExtractionResult,
         title: String = "Review Receipt",
         aiAvailability: AIAvailability? = nil,
         showsExtractionBanner: Bool = true,
         persist: @escaping @MainActor (ReceiptRecord) async throws -> Void,
         onCancel: @escaping () -> Void) {
        self.result = result
        self.title = title
        self.aiAvailability = aiAvailability
        self.showsExtractionBanner = showsExtractionBanner
        self.persist = persist
        self.onCancel = onCancel
        _draft = State(initialValue: result.draft)
    }

    /// Validation re-runs on every edit, so warnings disappear as they are fixed.
    private var issues: [ValidationIssue] { validator.validate(draft) }

    private var merchantIsEmpty: Bool {
        draft.merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canSave: Bool {
        !merchantIsEmpty && !isSaving && invalidAmounts.isEmpty && !issues.contains(.amountOutOfRange)
    }

    public var body: some View {
        Form {
            bannersSection
            detailsSection
            itemsSection
            totalsSection
            rawTextSection
            if isSaving { ProgressView("Saving receipt…") }
        }
        .disabled(isSaving)
        .interactiveDismissDisabled(isSaving)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if draft == result.draft && invalidAmounts.isEmpty { onCancel() } else { isConfirmingDiscard = true }
                }
                .disabled(isSaving)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .disabled(!canSave)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isShowingExplanation = true
                } label: {
                    Label("How this AI feature works", systemImage: "info.circle")
                }
                .disabled(isSaving)
            }
        }
        .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive, action: onCancel)
            Button("Keep Editing", role: .cancel) {}
        }
        .alert("Couldn’t Save Receipt", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
        .sheet(isPresented: $isShowingExplanation) {
            NavigationStack {
                AIExplanationView(aiAvailability: aiAvailability)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isShowingExplanation = false }
                        }
                    }
            }
        }
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        let record = draft.makeRecord()
        Task {
            defer { isSaving = false }
            do { try await persist(record) }
            catch { saveError = error.localizedDescription }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var bannersSection: some View {
        let methodBanner = methodBannerView
        if methodBanner != nil || !issues.isEmpty || !invalidAmounts.isEmpty {
            Section {
                methodBanner
                if !invalidAmounts.isEmpty {
                    BannerView(kind: .warning, title: "Correct invalid amounts before saving",
                               systemImage: "exclamationmark.triangle.fill")
                }
                ForEach(issues) { issue in
                    BannerView(kind: .warning, title: issueTitle(issue), message: issue.message,
                               systemImage: "exclamationmark.triangle.fill")
                }
            }
        }
    }

    /// How the receipt was read. Hidden when editing an already-saved receipt.
    private var methodBannerView: BannerView? {
        guard showsExtractionBanner else { return nil }
        return switch result.method {
        case .ai:
            BannerView(kind: .info, title: "Extracted by on-device AI",
                       message: "Check the details before saving. AI can make mistakes.",
                       systemImage: "sparkles")
        case .basic:
            BannerView(kind: .warning, title: "Extracted with the basic parser",
                       message: [result.fallbackReason?.message, "Check the details carefully."]
                           .compactMap { $0 }.joined(separator: " "),
                       systemImage: "text.magnifyingglass")
        case .manual:
            nil
        }
    }

    private func issueTitle(_ issue: ValidationIssue) -> String {
        switch issue {
        case .itemsDoNotMatchSubtotal: "Items don't match the subtotal"
        case .totalDoesNotAddUp: "Total doesn't add up"
        case .missingTotal: "Missing total"
        case .amountOutOfRange: "Amount is out of range"
        }
    }

    private var detailsSection: some View {
        Section("Details") {
            if let data = draft.imageData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 220)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Photo of the receipt")
            }

            TextField("Merchant", text: $draft.merchant)
                .textContentType(.organizationName)
                .accessibilityLabel("Merchant")
            if merchantIsEmpty {
                Label("Enter the merchant name to save.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            DatePicker("Date", selection: $draft.date, displayedComponents: [.date, .hourAndMinute])

            Picker("Category", selection: $draft.category) {
                ForEach(ReceiptCategory.allCases) { category in
                    Label(category.displayName, systemImage: category.systemImage).tag(category)
                }
            }
        }
    }

    private var itemsSection: some View {
        Section {
            ForEach($draft.lineItems) { $item in
                LineItemEditorRow(item: $item, invalidPrice: invalidText(for: .item(item.id)))
            }
            .onDelete { offsets in
                for offset in offsets { invalidAmounts[.item(draft.lineItems[offset].id)] = nil }
                draft.lineItems.remove(atOffsets: offsets)
            }
            .onMove { draft.lineItems.move(fromOffsets: $0, toOffset: $1) }

            Button {
                draft.lineItems.append(LineItemDraft())
            } label: {
                Label("Add Item", systemImage: "plus.circle")
            }
        } header: {
            HStack {
                Text("Items (\(draft.lineItems.count))")
                Spacer()
                if !draft.lineItems.isEmpty {
                    EditButton().font(.caption)
                }
            }
        } footer: {
            if !draft.lineItems.isEmpty {
                Text("Swipe left to delete. Tap Edit to reorder.")
            }
        }
    }

    private var totalsSection: some View {
        Section("Totals") {
            if !draft.lineItems.isEmpty, !issues.contains(.amountOutOfRange) {
                LabeledContent("Items total", value: Money.format(cents: draft.lineItemsSumCents))
                    .foregroundStyle(.secondary)
            }
            MoneyRow("Subtotal", cents: $draft.subtotalCents, invalidText: invalidText(for: .subtotal))
            MoneyRow("Tax", cents: $draft.taxCents, invalidText: invalidText(for: .tax))
            MoneyRow("Tip", cents: $draft.tipCents, invalidText: invalidText(for: .tip))
            MoneyRow("Total", cents: $draft.totalCents, invalidText: invalidText(for: .total))
                .font(.headline)

            // One-tap fixes for the validation warnings.
            if issues.contains(where: { if case .itemsDoNotMatchSubtotal = $0 { true } else { false } }) {
                Button("Set subtotal to items total") { draft.subtotalCents = draft.lineItemsSumCents }
                    .disabled(!invalidAmounts.isEmpty)
            }
            if issues.contains(where: { if case .totalDoesNotAddUp = $0 { true } else { false } }) {
                Button("Set total to subtotal + tax + tip") {
                    draft.totalCents = draft.subtotalCents + draft.taxCents + draft.tipCents
                }
                .disabled(!invalidAmounts.isEmpty)
            }
        }
    }

    private func invalidText(for field: AmountField) -> Binding<String?> {
        Binding(get: { invalidAmounts[field] }, set: { invalidAmounts[field] = $0 })
    }

    @ViewBuilder
    private var rawTextSection: some View {
        if !draft.rawText.isEmpty {
            Section {
                DisclosureGroup("Scanned text") {
                    Text(draft.rawText)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } footer: {
                Text("The text Apple Vision read from the photo, for comparing with the values above.")
            }
        }
    }
}

#Preview("AI result") {
    NavigationStack {
        ReceiptReviewView(
            result: ReceiptExtractionResult(draft: ReceiptDraft(record: SampleData.restaurant!)),
            onSave: { _ in }, onCancel: {}
        )
    }
}

#Preview("Basic parser with warning") {
    var draft = ReceiptDraft(record: SampleData.grocery!)
    draft.extractionMethod = .basic
    draft.totalCents += 100
    return NavigationStack {
        ReceiptReviewView(
            result: ReceiptExtractionResult(draft: draft, fallbackReason: .modelUnavailable("Apple Intelligence is turned off.")),
            onSave: { _ in }, onCancel: {}
        )
    }
}
