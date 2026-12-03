import SwiftUI

/// Shows each named processing step with a progress indicator, or a failure
/// with ways forward (Retake, Choose Photo, Enter Manually).
@MainActor
struct ProcessingView: View {
    let step: ScanStep
    let aiAvailability: AIAvailability
    var onCancel: () -> Void = {}
    var onRetake: () -> Void = {}
    var onEnterManually: () -> Void = {}

    var body: some View {
        ScrollView {
            if case .failed(let failure) = step {
                FailureView(failure: failure, onRetake: onRetake, onEnterManually: onEnterManually)
            } else {
                progress
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Processing receipt")
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 20) {
                ForEach(ProcessingStage.allCases, id: \.self) { stage in
                    StageRow(stage: stage, state: stage.state(for: step), aiAvailability: aiAvailability)
                }
            }

            Label(privacyNote, systemImage: "lock.shield")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button("Cancel", role: .cancel, action: onCancel)
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
        }
        .padding()
    }

    private var privacyNote: String {
        if case .available = aiAvailability {
            "Everything runs on this iPhone. Your receipt never leaves the device."
        } else {
            "On-device AI is unavailable, so the basic parser will read the receipt. Nothing leaves the device."
        }
    }
}

// MARK: - Stages

enum ProcessingStage: CaseIterable {
    case readingText, extracting, categorizing

    enum State { case pending, active, done }

    func state(for step: ScanStep) -> State {
        let current: Int
        switch step {
        case .idle, .capturing: current = -1
        case .readingText: current = 0
        case .extracting: current = 1
        case .categorizing: current = 2
        case .review: current = 3
        case .failed: current = -1
        }
        let mine = Self.allCases.firstIndex(of: self) ?? 0
        return mine < current ? .done : (mine == current ? .active : .pending)
    }

    var title: String {
        switch self {
        case .readingText: "Reading text"
        case .extracting: "Extracting details"
        case .categorizing: "Categorizing"
        }
    }

    func detail(_ ai: AIAvailability) -> String {
        switch self {
        case .readingText: "Apple Vision finds the printed text"
        case .extracting:
            if case .available = ai { "The on-device AI model finds items and totals" } else { "The basic parser finds items and totals" }
        case .categorizing: "Choosing a spending category"
        }
    }
}

@MainActor
private struct StageRow: View {
    let stage: ProcessingStage
    let state: ProcessingStage.State
    let aiAvailability: AIAvailability

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            // Icon shape and text both carry the state, not colour alone.
            Group {
                switch state {
                case .done:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .active:
                    ProgressView()
                case .pending:
                    Image(systemName: "circle").foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 24)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(stage.title)
                    .font(.headline)
                    .foregroundStyle(state == .pending ? .secondary : .primary)
                Text(stage.detail(aiAvailability))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(stage.title), \(stateLabel)")
        .accessibilityHint(stage.detail(aiAvailability))
    }

    private var stateLabel: String {
        switch state {
        case .done: "done"
        case .active: "in progress"
        case .pending: "waiting"
        }
    }
}

@MainActor
private struct FailureView: View {
    let failure: ScanFailure
    let onRetake: () -> Void
    let onEnterManually: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(failure.title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text(failure.message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            VStack(spacing: 12) {
                Button(action: onRetake) {
                    Label(failure == .cameraUnavailable ? "Choose Another Way" : "Retake",
                          systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button(action: onEnterManually) {
                    Label("Enter Manually", systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
        }
        .padding()
    }
}

#Preview("Extracting") {
    ProcessingView(step: .extracting, aiAvailability: .available)
}

#Preview("Failed") {
    ProcessingView(step: .failed(.noTextFound), aiAvailability: .available)
}
