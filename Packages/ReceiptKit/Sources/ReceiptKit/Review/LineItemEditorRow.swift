import SwiftUI

/// Edits one line item: name, quantity and unit price. Changing the quantity
/// or unit price recalculates the line total; until then the printed total
/// is kept (weighed produce, for example, isn't a simple quantity × price).
@MainActor
struct LineItemEditorRow: View {
    @Binding var item: LineItemDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Item name", text: $item.name)
                .font(.body.weight(.medium))
                .accessibilityLabel("Item name")

            // Stacks vertically at large text sizes so nothing gets truncated.
            ViewThatFits(in: .horizontal) {
                HStack { quantity; Spacer(); price }
                VStack(alignment: .leading) { quantity; price }
            }

            Text("Line total: \(Money.format(cents: item.totalCents))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .onChange(of: item.quantity) { _, _ in recalculate() }
        .onChange(of: item.unitPriceCents) { _, _ in recalculate() }
    }

    private var quantity: some View {
        Stepper(value: $item.quantity, in: 1...999) {
            Text("Qty \(item.quantity)")
        }
        .fixedSize()
        .accessibilityLabel("Quantity")
        .accessibilityValue("\(item.quantity)")
    }

    private var price: some View {
        HStack {
            Text("Each").foregroundStyle(.secondary)
            MoneyField("Unit price for \(item.name)", cents: $item.unitPriceCents)
                .frame(minWidth: 80)
        }
    }

    private func recalculate() {
        item.totalCents = item.unitPriceCents * Int64(item.quantity)
    }
}
