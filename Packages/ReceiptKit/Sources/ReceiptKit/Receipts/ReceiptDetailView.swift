import SwiftUI

/// One saved receipt: photo, items, totals, Edit, Delete and "Split this bill",
/// which hands off to the partner's bill splitter via `Route.splitter`.
@MainActor
public struct ReceiptDetailView: View {
    private let receiptID: UUID
    @Environment(ReceiptLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    @State private var isShowingPhoto = false

    public init(receiptID: UUID) {
        self.receiptID = receiptID
    }

    public var body: some View {
        if let receipt = library.receipt(id: receiptID) {
            content(receipt)
        } else {
            ContentUnavailableView("Receipt Not Found", systemImage: "questionmark.folder",
                                   description: Text("It may have been deleted."))
        }
    }

    private func content(_ receipt: ReceiptRecord) -> some View {
        List {
            Section { header(receipt) }

            Section {
                NavigationLink(value: Route.splitter(receipt.id)) {
                    Label("Split this bill", systemImage: "person.2")
                        .font(.headline)
                }
            }

            if let data = receipt.imageData, let image = UIImage(data: data) {
                Section("Photo") {
                    Button { isShowingPhoto = true } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 240)
                            .frame(maxWidth: .infinity)
                    }
                    .accessibilityLabel("Photo of the receipt. Double-tap to enlarge.")
                    .sheet(isPresented: $isShowingPhoto) { PhotoViewer(image: image) }
                }
            }

            Section("Items") {
                if receipt.lineItems.isEmpty {
                    Text("No items recorded").foregroundStyle(.secondary)
                }
                ForEach(receipt.sortedLineItems) { item in
                    LineItemRow(item: item)
                }
            }

            Section("Totals") {
                totalRow("Subtotal", receipt.subtotalCents)
                totalRow("Tax", receipt.taxCents)
                if receipt.tipCents != 0 { totalRow("Tip", receipt.tipCents) }
                totalRow("Total", receipt.totalCents).font(.headline)
            }

            Section {
                Button("Delete Receipt", role: .destructive) { isConfirmingDelete = true }
            }
        }
        .navigationTitle(receipt.merchant.isEmpty ? "Receipt" : receipt.merchant)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Edit") { isEditing = true }
        }
        .sheet(isPresented: $isEditing) {
            NavigationStack {
                ReceiptReviewView(
                    result: ReceiptExtractionResult(draft: ReceiptDraft(record: receipt)),
                    title: "Edit Receipt",
                    showsExtractionBanner: false,
                    persist: { updated in
                        try await library.persistReviewed(updated, replacing: true)
                        isEditing = false
                    },
                    onCancel: { isEditing = false }
                )
            }
        }
        .confirmationDialog("Delete this receipt?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    if await library.delete(id: receipt.id) { dismiss() }
                }
            }
        } message: {
            Text("This removes the expense from your dashboard. Saved splits remain in Split History.")
        }
        .libraryErrorAlert(library)
    }

    private func header(_ receipt: ReceiptRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(receipt.merchant.isEmpty ? "Unknown merchant" : receipt.merchant)
                .font(.title2.bold())
            Text(receipt.date.formatted(date: .long, time: .shortened))
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Label(receipt.category.displayName, systemImage: receipt.category.systemImage)
                Label(methodText(receipt.extractionMethod), systemImage: methodIcon(receipt.extractionMethod))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func totalRow(_ title: String, _ cents: Int64) -> some View {
        LabeledContent(title, value: Money.format(cents: cents))
    }

    private func methodText(_ method: ExtractionMethod) -> String {
        switch method {
        case .ai: "Read by on-device AI"
        case .basic: "Read by basic parser"
        case .manual: "Entered manually"
        }
    }

    private func methodIcon(_ method: ExtractionMethod) -> String {
        switch method {
        case .ai: "sparkles"
        case .basic: "text.magnifyingglass"
        case .manual: "square.and.pencil"
        }
    }
}

@MainActor
private struct LineItemRow: View {
    let item: LineItemRecord

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                if item.quantity > 1 {
                    Text("\(item.quantity) × \(Money.format(cents: item.unitPriceCents))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(Money.format(cents: item.totalCents)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Full-screen, zoomable receipt photo.
@MainActor
private struct PhotoViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel("Photo of the receipt")
            }
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

#Preview {
    let library = ReceiptLibrary.preview()
    return NavigationStack {
        ReceiptDetailView(receiptID: SampleData.restaurant!.id)
            .receiptKitDestinations()
    }
    .environment(library)
}
