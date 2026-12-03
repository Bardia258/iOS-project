import SwiftUI

@MainActor
struct BillSplitterView: View {
    enum TipMode: String, CaseIterable, Identifiable {
        case percentage = "Percentage"
        case amount = "Amount"
        var id: Self { self }
    }

    @Environment(SplitHistory.self) private var history
    @Environment(\.dismiss) private var dismiss
    @State private var receipt: ReceiptRecord
    @State private var billID = UUID()
    @State private var participants: [SplitParticipant] = []
    @State private var name = ""
    @State private var speakerID: UUID?
    @State private var instructions = ""
    @State private var assignments: SplitAssignments = [:]
    @State private var suggestions: SplitAssignments?
    @State private var suggestionTask: Task<Void, Never>?
    @State private var status: String?
    @State private var tipMode: TipMode = .percentage
    @State private var tipPercent: Int
    @State private var tipAmount = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    private let currencyCode: String

    init(receipt: ReceiptRecord, currencyCode: String, defaultTip: Int) {
        _receipt = State(initialValue: receipt)
        _tipPercent = State(initialValue: receipt.tipCents > 0 ? 0 : defaultTip)
        self.currencyCode = currencyCode
    }

    var body: some View {
        Group {
            switch Result(catching: { try SplitCalculator(receipt: receipt) }) {
            case .success(let calculator):
                form(calculator)
            case .failure(let error):
                ContentUnavailableView("Receipt Needs Review", systemImage: "doc.text.magnifyingglass",
                                       description: Text(error.localizedDescription))
            }
        }
        .navigationTitle("Split Bill")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { suggestionTask?.cancel() }
        .alert("Couldn’t Complete Action", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func form(_ calculator: SplitCalculator) -> some View {
        let unassigned = calculator.units.filter { assignments[$0.id, default: []].isEmpty }
        let result = Result {
            try calculator.calculate(participants: participants, assignments: assignments, extraTip: readTip())
        }
        return Form {
            Section("Receipt") {
                LabeledContent(receipt.merchant, value: money(receipt.totalCents))
                if receipt.taxCents > calculator.taxCents {
                    Text("The printed tax is included in the item prices.").font(.footnote).foregroundStyle(.secondary)
                }
                if receipt.tipCents > calculator.receiptTipCents {
                    Text("The printed tip is included in the item prices.").font(.footnote).foregroundStyle(.secondary)
                }
                Text("Splitting preserves the original expense in your dashboard.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            peopleSection
            aiSection(unassigned)
            if let suggestions {
                suggestionsSection(suggestions, units: unassigned)
            }
            Section {
                ForEach(calculator.units) { unit in assignmentRow(unit) }
            } header: {
                Text("Items (\(unassigned.count) unassigned)")
            } footer: {
                Text("Select multiple people to share one unit equally. Quantities are listed as individual units.")
            }
            tipSection(calculator)
            Section("What Each Person Owes") {
                switch result {
                case .success(let totals):
                    SplitTotalsRows(totals: totals, currencyCode: currencyCode)
                    Button("Save Split") { save(totals, units: calculator.units) }
                        .disabled(suggestionTask != nil || suggestions != nil || isSaving)
                    if isSaving { ProgressView("Saving split…") }
                case .failure(let error):
                    Text(error.localizedDescription).foregroundStyle(.secondary)
                }
            }
        }
        .disabled(isSaving)
        .interactiveDismissDisabled(isSaving)
    }

    private var peopleSection: some View {
        Section("Participants") {
            ForEach(participants) { person in Text(person.name) }
                .onDelete(perform: removeParticipants)
            if participants.count < SplitCalculator.maxParticipants {
                TextField("Participant name", text: $name)
                    .textContentType(.name)
                    .onSubmit(addParticipant)
                Button("Add Participant", action: addParticipant)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if !participants.isEmpty {
                Picker("“I” refers to", selection: $speakerID) {
                    ForEach(participants) { person in Text(person.name).tag(Optional(person.id)) }
                }
                .onChange(of: speakerID) { _, _ in clearSuggestions() }
            }
        }
        .disabled(suggestionTask != nil)
    }

    private func aiSection(_ unassigned: [SplitUnit]) -> some View {
        Section("Describe Who Ordered the Unassigned Items") {
            if case .unavailable(let reason) = SplitAssignmentAI.availability {
                Text("\(reason) You can assign items below.")
                    .foregroundStyle(.secondary)
            } else {
                TextField("I had the burger. Alex and I shared the fries.", text: $instructions, axis: .vertical)
                    .lineLimit(2...5)
                    .accessibilityLabel("Bill-splitting instructions")
                    .disabled(suggestionTask != nil)
                    .onChange(of: instructions) { _, _ in clearSuggestions() }
                Button("Suggest Assignments with AI") { suggest(for: unassigned) }
                    .disabled(participants.isEmpty || unassigned.isEmpty || suggestionTask != nil
                              || instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if suggestionTask != nil { ProgressView("Matching items…") }
            if let status { Text(status).foregroundStyle(.secondary) }
        }
    }

    private func suggestionsSection(_ suggested: SplitAssignments, units: [SplitUnit]) -> some View {
        Section {
            ForEach(units) { unit in
                if let group = suggested[unit.id] {
                    LabeledContent {
                        Text(names(for: group))
                    } label: {
                        Text(unit.label)
                        Text(money(unit.cents))
                    }
                }
            }
            Button("Apply Suggestions") {
                for (id, group) in suggested { assignments[id] = group }
                suggestions = nil
                status = "Suggestions applied. You can correct them in Items."
            }
            Button("Discard Suggestions", role: .cancel, action: clearSuggestions)
        } header: {
            Text("Review AI Suggestions")
        } footer: {
            Text("\(units.count - suggested.count) remaining unassigned after applying. Check each match against your receipt and instructions.")
        }
    }

    private func assignmentRow(_ unit: SplitUnit) -> some View {
        DisclosureGroup {
            if participants.isEmpty { Text("Add participants first.").foregroundStyle(.secondary) }
            ForEach(participants) { person in
                Toggle(person.name, isOn: Binding(
                    get: { assignments[unit.id, default: []].contains(person.id) },
                    set: { isOn in
                        if isOn { assignments[unit.id, default: []].insert(person.id) }
                        else { assignments[unit.id, default: []].remove(person.id) }
                        clearSuggestions()
                    }
                ))
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(unit.label)
                Text("\(money(unit.cents)) · \(names(for: assignments[unit.id, default: []]))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .disabled(suggestionTask != nil)
    }

    private func tipSection(_ calculator: SplitCalculator) -> some View {
        Section {
            Picker("Extra Tip Type", selection: $tipMode) {
                ForEach(TipMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
            }
            switch tipMode {
            case .percentage:
                Stepper("Extra tip: \(tipPercent)%", value: $tipPercent, in: 0...100)
            case .amount:
                TextField("Extra tip amount", text: $tipAmount).keyboardType(.decimalPad)
            }
        } header: {
            Text("Extra Tip")
        } footer: {
            if calculator.hasPrintedTip {
                Text("The printed tip is already included in the bill. Add an extra tip only if intended.")
            } else {
                Text("Percentages use the subtotal before tax and printed gratuity. Tax and tip are shared in proportion to item costs.")
            }
        }
    }

    private func addParticipant() {
        guard suggestionTask == nil else { return }
        let person = SplitParticipant(name: name)
        guard SplitCalculator.validParticipants(participants + [person]) else {
            errorMessage = "Use a unique name of 1–40 characters and up to \(SplitCalculator.maxParticipants) people."
            return
        }
        participants.append(person)
        if speakerID == nil { speakerID = person.id }
        name = ""
        clearSuggestions()
    }

    private func removeParticipants(at offsets: IndexSet) {
        let removed = Set(offsets.map { participants[$0].id })
        participants.remove(atOffsets: offsets)
        for id in Array(assignments.keys) { assignments[id]?.subtract(removed) }
        if let speakerID, removed.contains(speakerID) { self.speakerID = participants.first?.id }
        clearSuggestions()
    }

    private func suggest(for units: [SplitUnit]) {
        guard suggestionTask == nil, let speakerID else { return }
        clearSuggestions()
        let request = SplitAssignmentRequest(units: units, participants: participants,
                                             speakerID: speakerID, instructions: instructions)
        suggestionTask = Task {
            defer { suggestionTask = nil }
            do {
                let proposed = try await SplitAssignmentAI.suggest(request)
                try Task.checkCancellation()
                if proposed.isEmpty {
                    status = "AI couldn’t find a clear match. Clarify your instructions or assign items below."
                } else {
                    suggestions = proposed
                }
            } catch {
                guard !Task.isCancelled else { return }
                if error is SplitError {
                    status = "\(error.localizedDescription) You can assign items below."
                } else {
                    status = "AI couldn’t process these instructions. Try a shorter description or assign items below."
                }
            }
        }
    }

    private func clearSuggestions() {
        suggestions = nil
        status = nil
    }

    private func readTip() throws -> SplitTip {
        guard tipMode == .amount else { return .percent(tipPercent) }
        return try .amount(SplitCalculator.tipAmount(from: tipAmount))
    }

    private func save(_ totals: SplitTotals, units: [SplitUnit]) {
        guard !isSaving, suggestionTask == nil, suggestions == nil else { return }
        isSaving = true
        let bill = SplitBillRecord(id: billID, receipt: receipt, currencyCode: currencyCode,
                                   units: units, assignments: assignments, totals: totals)
        Task {
            defer { isSaving = false }
            do {
                try await history.save(bill, for: receipt)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func names(for people: Set<UUID>) -> String {
        people.isEmpty ? "Unassigned" : participants.filter { people.contains($0.id) }.map(\.name).joined(separator: ", ")
    }

    private func money(_ cents: Int64) -> String {
        Money.format(cents: cents, currencyCode: currencyCode)
    }
}

@MainActor
struct SplitTotalsRows: View {
    let totals: SplitTotals
    let currencyCode: String

    var body: some View {
        ForEach(totals.charges, id: \.participant.id) { charge in
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent(charge.participant.name, value: money(charge.totalCents)).font(.headline)
                LabeledContent("Items", value: money(charge.subtotalCents))
                LabeledContent("Tax", value: money(charge.taxCents))
                if totals.receiptTipCents > 0 { LabeledContent("Receipt tip", value: money(charge.receiptTipCents)) }
                if totals.extraTipCents > 0 { LabeledContent("Extra tip", value: money(charge.extraTipCents)) }
            }
        }
        LabeledContent("Bill Total", value: money(totals.totalCents)).font(.headline)
    }

    private func money(_ cents: Int64) -> String {
        Money.format(cents: cents, currencyCode: currencyCode)
    }
}
