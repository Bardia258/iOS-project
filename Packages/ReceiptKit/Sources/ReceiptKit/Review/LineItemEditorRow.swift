import SwiftUI

/// Edits one line item: name, quantity and unit price. Changing the quantity
/// or unit price recalculates the line total; until then the printed total
/// is kept (weighed produce, for example, isn't a simple quantity × price).
@MainActor
struct LineItemEditorRow: View {
    @Binding var item: LineItemDraft
    @Binding var invalidPrice: String?

    private var calculatedTotal: Int64? {
        Money.lineTotal(unitPriceCents: item.unitPriceCents, quantity: item.quantity)
    }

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

            if calculatedTotal == nil {
                Label("Line total is too large", systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            } else {
                Text("Line total: \(Money.format(cents: item.totalCents))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var quantity: some View {
        Stepper(value: Binding(get: { item.quantity }, set: { value in
            item.quantity = value
            recalculate()
        }), in: 1...999) {
            Text("Qty \(item.quantity)")
        }
        .fixedSize()
        .accessibilityLabel("Quantity")
        .accessibilityValue("\(item.quantity)")
    }

    private var price: some View {
        HStack {
            Text("Each").foregroundStyle(.secondary)
            MoneyField("Unit price for \(item.name)", cents: Binding(get: { item.unitPriceCents }, set: { value in
                item.unitPriceCents = value
                recalculate()
            }), invalidText: $invalidPrice)
                .frame(minWidth: 80)
        }
    }

    private func recalculate() {
        if let calculatedTotal { item.totalCents = calculatedTotal }
    }
}
