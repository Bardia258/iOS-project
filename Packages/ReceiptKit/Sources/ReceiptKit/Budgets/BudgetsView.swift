import SwiftUI

/// Placeholder until Phase 7 adds budget management.
@MainActor
public struct BudgetsView: View {
    public init() {}

    public var body: some View {
        ContentUnavailableView("Budgets", systemImage: "chart.pie", description: Text("Coming in Phase 7."))
            .navigationTitle("Budgets")
    }
}
