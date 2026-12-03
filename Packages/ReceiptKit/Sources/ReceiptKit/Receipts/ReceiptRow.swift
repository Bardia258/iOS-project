import SwiftUI

/// One receipt in a list: category icon, merchant, date and total.
@MainActor
struct ReceiptRow: View {
    let receipt: ReceiptRecord

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: receipt.category)

            VStack(alignment: .leading, spacing: 2) {
                Text(receipt.merchant.isEmpty ? "Unknown merchant" : receipt.merchant)
                    .font(.headline)
                    .lineLimit(2)
                Text("\(receipt.date.formatted(date: .abbreviated, time: .omitted)) · \(receipt.category.displayName)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(Money.format(cents: receipt.totalCents))
                .font(.body.monospacedDigit().weight(.semibold))
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let merchant = receipt.merchant.isEmpty ? "Unknown merchant" : receipt.merchant
        return "\(merchant), \(receipt.category.displayName), \(receipt.date.formatted(date: .long, time: .omitted)), \(Money.format(cents: receipt.totalCents))"
    }
}

/// The category's SF Symbol in a tinted circle. Decorative: the category name
/// is always shown (or spoken) next to it.
@MainActor
struct CategoryIcon: View {
    let category: ReceiptCategory
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 36

    var body: some View {
        Image(systemName: category.systemImage)
            .font(.body)
            .foregroundStyle(.tint)
            .frame(width: size, height: size)
            .background(.tint.opacity(0.12), in: Circle())
            .accessibilityHidden(true)
    }
}

#Preview {
    List(SampleData.receipts) { ReceiptRow(receipt: $0) }
}
