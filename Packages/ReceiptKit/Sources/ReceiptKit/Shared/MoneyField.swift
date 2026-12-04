import SwiftUI

/// A text field for an amount of money, bound to `Int64` cents.
///
/// The user types freely ("12.5", "$12.50", "12,50"); valid input updates
/// the cents immediately, invalid input shows a message (text and icon, not
/// colour alone). Invalid text is kept in the parent so it can block saving
/// even if the field scrolls away or loses focus.
@MainActor
struct MoneyField: View {
    let title: String
    @Binding var cents: Int64
    @Binding var invalidText: String?

    @State private var text = ""
    @FocusState private var isFocused: Bool

    init(_ title: String, cents: Binding<Int64>, invalidText: Binding<String?>) {
        self.title = title
        self._cents = cents
        self._invalidText = invalidText
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            TextField("0.00", text: Binding(get: { text }, set: { updateText($0) }))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($isFocused)
                .accessibilityLabel(title)
                .accessibilityValue(invalidText != nil ? "Not a valid amount" : Money.format(cents: cents))
                .onAppear { text = invalidText ?? Self.display(cents) }
                .onChange(of: isFocused) { _, focused in
                    if !focused && invalidText == nil { text = Self.display(cents) }
                }
                .onChange(of: cents) { _, newCents in
                    // Updated from outside (e.g. "Use items total"): show it.
                    if !isFocused && invalidText == nil { text = Self.display(newCents) }
                }

            if invalidText != nil {
                Label("Not a valid amount", systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func updateText(_ newText: String) {
        text = newText
        if newText.trimmingCharacters(in: .whitespaces).isEmpty {
            cents = 0
            invalidText = nil
        } else if let parsed = Money.cents(from: newText) {
            cents = parsed
            invalidText = nil
        } else {
            invalidText = newText
        }
    }

    /// Plain number for editing, without a currency symbol: 1234 -> "12.34".
    nonisolated static func display(_ cents: Int64) -> String {
        Money.decimal(fromCents: cents)
            .formatted(.number.precision(.fractionLength(2)).grouping(.never))
    }
}

/// A form row: label on the left, money field on the right.
@MainActor
struct MoneyRow: View {
    let title: String
    @Binding var cents: Int64
    @Binding var invalidText: String?

    init(_ title: String, cents: Binding<Int64>, invalidText: Binding<String?>) {
        self.title = title
        self._cents = cents
        self._invalidText = invalidText
    }

    var body: some View {
        LabeledContent {
            MoneyField(title, cents: $cents, invalidText: $invalidText)
        } label: {
            Text(title)
        }
    }
}
