import SwiftUI

/// A text field for an amount of money, bound to `Int64` cents.
///
/// The user types freely ("12.5", "$12.50", "12,50"); valid input updates
/// the cents immediately, invalid input shows a message (text and icon, not
/// colour alone) and leaves the last valid value in place. When the field
/// loses focus the text is reformatted ("12.5" -> "12.50").
@MainActor
struct MoneyField: View {
    let title: String
    @Binding var cents: Int64

    @State private var text = ""
    @State private var isInvalid = false
    @FocusState private var isFocused: Bool

    init(_ title: String, cents: Binding<Int64>) {
        self.title = title
        self._cents = cents
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            TextField("0.00", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($isFocused)
                .accessibilityLabel(title)
                .accessibilityValue(isInvalid ? "Not a valid amount" : Money.format(cents: cents))
                .onAppear { text = Self.display(cents) }
                .onChange(of: text) { _, newText in parse(newText) }
                .onChange(of: isFocused) { _, focused in
                    if !focused {
                        text = Self.display(cents)
                        isInvalid = false
                    }
                }
                .onChange(of: cents) { _, newCents in
                    // Updated from outside (e.g. "Use items total"): show it.
                    if !isFocused { text = Self.display(newCents) }
                }

            if isInvalid {
                Label("Not a valid amount", systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func parse(_ newText: String) {
        if newText.trimmingCharacters(in: .whitespaces).isEmpty {
            cents = 0
            isInvalid = false
        } else if let parsed = Money.cents(from: newText) {
            cents = parsed
            isInvalid = false
        } else {
            isInvalid = true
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

    init(_ title: String, cents: Binding<Int64>) {
        self.title = title
        self._cents = cents
    }

    var body: some View {
        LabeledContent {
            MoneyField(title, cents: $cents)
        } label: {
            Text(title)
        }
    }
}
