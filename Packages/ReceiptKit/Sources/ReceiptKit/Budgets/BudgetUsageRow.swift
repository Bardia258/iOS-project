import SwiftUI

/// A budget's progress bar with spent / limit and a status line. The status
/// is spelled out with an icon ("Over by $12.00"), so it never relies on the
/// bar's colour alone.
@MainActor
struct BudgetUsageRow: View {
    let usage: BudgetUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(usage.title, systemImage: usage.systemImage)
                    .font(.headline)
                Spacer()
                Text("\(Money.format(cents: usage.spentCents)) of \(Money.format(cents: usage.budget.limitCents))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: min(usage.fraction, 1))
                .tint(tint)

            Label(statusText, systemImage: statusIcon)
                .font(.subheadline)
                .foregroundStyle(usage.status == .onTrack ? Color.secondary : tint)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(usage.title) budget")
        .accessibilityValue("\(Money.format(cents: usage.spentCents)) spent of \(Money.format(cents: usage.budget.limitCents)). \(statusText).")
    }

    private var tint: Color {
        switch usage.status {
        case .onTrack: .green
        case .nearLimit: .orange
        case .over: .red
        }
    }

    private var statusText: String {
        switch usage.status {
        case .over: "Over by \(Money.format(cents: -usage.remainingCents))"
        case .nearLimit: "\(Money.format(cents: usage.remainingCents)) left, nearly at the limit"
        case .onTrack: "\(Money.format(cents: usage.remainingCents)) left"
        }
    }

    private var statusIcon: String {
        switch usage.status {
        case .over: "exclamationmark.triangle.fill"
        case .nearLimit: "exclamationmark.circle"
        case .onTrack: "checkmark.circle"
        }
    }
}
