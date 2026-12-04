import SwiftUI

/// Overall and per-category monthly budgets with this month's progress.
/// Tap a budget to edit it, swipe to delete, + to add.
@MainActor
public struct BudgetsView: View {
    @Environment(ReceiptLibrary.self) private var library
    @State private var editing: BudgetEditRequest?

    private let stats = SpendingStats()

    public init() {}

    private var usages: [BudgetUsage] {
        stats.budgetUsage(library.budgets, receipts: library.receipts, month: Date())
    }

    /// Overall plus every category, minus those that already have a budget.
    private var canAddMore: Bool {
        library.budgets.count < ReceiptCategory.allCases.count + 1
    }

    public var body: some View {
        List {
            if !usages.isEmpty {
                Section {
                    ForEach(usages) { usage in
                        Button {
                            editing = BudgetEditRequest(budget: usage.budget)
                        } label: {
                            BudgetUsageRow(usage: usage)
                        }
                        .foregroundStyle(.primary)
                        .accessibilityHint("Double-tap to edit")
                    }
                    .onDelete(perform: delete)
                } header: {
                    Text(Date().formatted(.dateTime.month(.wide).year()))
                } footer: {
                    Text("Spending includes tax and tip. Budgets reset at the start of each month.")
                }
            }
        }
        .overlay {
            if library.isLoaded && library.budgets.isEmpty {
                ContentUnavailableView {
                    Label("No Budgets", systemImage: "chart.pie")
                } description: {
                    Text("Set a monthly limit overall or for a category, and the dashboard will warn you as you approach it.")
                } actions: {
                    Button("Add Budget") { editing = BudgetEditRequest(budget: nil) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("Budgets")
        .toolbar {
            Button {
                editing = BudgetEditRequest(budget: nil)
            } label: {
                Label("Add Budget", systemImage: "plus")
            }
            .disabled(!canAddMore)
        }
        .sheet(item: $editing) { request in
            NavigationStack {
                BudgetEditorView(existing: request.budget, allBudgets: library.budgets) { budget in
                    Task { await library.saveBudget(budget) }
                }
            }
        }
        .task {
            if !library.isLoaded { await library.load() }
        }
        .libraryErrorAlert(library)
    }

    private func delete(at offsets: IndexSet) {
        let ids = offsets.map { usages[$0].id }
        Task {
            for id in ids { await library.deleteBudget(id: id) }
        }
    }
}

/// Which budget the editor sheet is for (`nil` = a new one).
struct BudgetEditRequest: Identifiable {
    let id = UUID()
    let budget: BudgetRecord?
}

/// Add or edit one budget: scope (overall or a category) and monthly limit.
@MainActor
struct BudgetEditorView: View {
    let existing: BudgetRecord?
    let allBudgets: [BudgetRecord]
    let onSave: (BudgetRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var category: ReceiptCategory?
    @State private var limitCents: Int64
    @State private var invalidLimit: String?

    init(existing: BudgetRecord?, allBudgets: [BudgetRecord], onSave: @escaping (BudgetRecord) -> Void) {
        self.existing = existing
        self.allBudgets = allBudgets
        self.onSave = onSave
        _limitCents = State(initialValue: existing?.limitCents ?? 0)
        // A new budget starts on the first scope that doesn't have one yet.
        let taken = Set(allBudgets.map(\.category))
        let scopes: [ReceiptCategory?] = [nil] + ReceiptCategory.allCases.map { Optional($0) }
        let initial: ReceiptCategory?
        if let existing {
            initial = existing.category
        } else {
            initial = scopes.first { !taken.contains($0) } ?? nil
        }
        _category = State(initialValue: initial)
    }

    private var error: BudgetValidationError? {
        BudgetValidator.validate(limitCents: limitCents, category: category,
                                 editingID: existing?.id, existing: allBudgets)
    }

    var body: some View {
        Form {
            Section {
                Picker("Applies to", selection: $category) {
                    Label("Overall (all spending)", systemImage: "chart.pie").tag(ReceiptCategory?.none)
                    ForEach(ReceiptCategory.allCases) { category in
                        Label(category.displayName, systemImage: category.systemImage).tag(ReceiptCategory?.some(category))
                    }
                }
                MoneyRow("Monthly limit", cents: $limitCents, invalidText: $invalidLimit)
            } footer: {
                if invalidLimit == nil, let error {
                    Label(error.message, systemImage: "exclamationmark.circle")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(existing == nil ? "New Budget" : "Edit Budget")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    var budget = existing ?? BudgetRecord(category: category, limitCents: limitCents)
                    budget.category = category
                    budget.limitCents = limitCents
                    onSave(budget)
                    dismiss()
                }
                .disabled(invalidLimit != nil || error != nil)
            }
        }
    }
}

#Preview {
    NavigationStack { BudgetsView() }
        .environment(ReceiptLibrary.demo())
}
