import PhotosUI
import SwiftUI

/// The whole "add a receipt" flow, presented as a sheet:
/// choose source -> camera or photo -> processing -> review -> save.
///
/// The app target must declare `NSCameraUsageDescription` and
/// `NSPhotoLibraryUsageDescription` in its Info.plist.
@MainActor
public struct ScanFlowView: View {
    private let initialSource: ScanSource?
    private let onSave: (ReceiptRecord) -> Void

    @State private var model: ScanFlowModel
    @State private var photoItem: PhotosPickerItem?
    @State private var isShowingPhotoPicker = false
    @State private var didStart = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    /// - Parameters:
    ///   - source: start straight away with this source, or `nil` to let the user choose.
    ///   - onSave: called with the reviewed receipt; the sheet then dismisses itself.
    public init(source: ScanSource? = nil,
                model: ScanFlowModel? = nil,
                onSave: @escaping (ReceiptRecord) -> Void) {
        self.initialSource = source
        self.onSave = onSave
        _model = State(wrappedValue: model ?? ScanFlowModel())
    }

    public var body: some View {
        @Bindable var model = model
        NavigationStack {
            content
                .toolbar {
                    if !isReviewing {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") {
                                model.cancel()
                                dismiss()
                            }
                        }
                    }
                }
        }
        .interactiveDismissDisabled(model.isProcessing || isReviewing)
        .fullScreenCover(isPresented: $model.isShowingCamera) {
            DocumentCameraView { outcome in model.cameraFinished(outcome) }
                .ignoresSafeArea()
        }
        .photosPicker(isPresented: $isShowingPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            // The completion-handler form hands back only `Data` (Sendable),
            // then we hop to the main actor to update the model.
            let model = self.model
            _ = item.loadTransferable(type: Data.self) { result in
                let data = try? result.get()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if let data {
                            model.processPhoto(data: data)
                        } else {
                            model.photoLoadFailed()
                        }
                    }
                }
            }
        }
        .alert("Camera access is off", isPresented: $model.showCameraPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Choose Photo") { isShowingPhotoPicker = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow camera access in Settings to scan receipts, or choose a photo instead.")
        }
        .task {
            // Run once, not every time the view reappears.
            guard !didStart else { return }
            didStart = true
            model.prepare()
            await begin(initialSource)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.step {
        case .idle, .capturing:
            SourcePicker(isCameraAvailable: model.isCameraAvailable) { source in
                Task { await begin(source) }
            }
            .navigationTitle("Add Receipt")
        case .readingText, .extracting, .categorizing, .failed:
            ProcessingView(
                step: model.step,
                aiAvailability: model.aiAvailability,
                onCancel: { model.cancel() },
                onRetake: { model.retake() },
                onEnterManually: { model.enterManually() }
            )
            .navigationTitle("Scanning")
            .navigationBarTitleDisplayMode(.inline)
        case .review(let result):
            reviewScreen(result)
        }
    }

    private var isReviewing: Bool {
        if case .review = model.step { true } else { false }
    }

    @ViewBuilder
    private func reviewScreen(_ result: ReceiptExtractionResult) -> some View {
        ReviewStepPlaceholder(result: result) {
            onSave(result.draft.makeRecord())
            dismiss()
        } onCancel: {
            model.cancel()
            dismiss()
        }
    }

    private func begin(_ source: ScanSource?) async {
        switch source {
        case .camera: await model.startCamera()
        case .photoLibrary: isShowingPhotoPicker = true
        case .manual: model.enterManually()
        case nil: break
        }
    }
}

/// The three ways to add a receipt.
@MainActor
private struct SourcePicker: View {
    let isCameraAvailable: Bool
    let choose: (ScanSource) -> Void

    var body: some View {
        List {
            Section {
                Button { choose(.camera) } label: {
                    Label("Scan with Camera", systemImage: "doc.viewfinder")
                }
                Button { choose(.photoLibrary) } label: {
                    Label("Choose Photo", systemImage: "photo.on.rectangle")
                }
                Button { choose(.manual) } label: {
                    Label("Enter Manually", systemImage: "square.and.pencil")
                }
            } footer: {
                if !isCameraAvailable {
                    Text("The document scanner isn't available on this device. Choose a photo of a receipt instead.")
                }
            }
        }
    }
}

/// Temporary review step until the full review screen exists (Phase 5).
@MainActor
private struct ReviewStepPlaceholder: View {
    let result: ReceiptExtractionResult
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        List {
            LabeledContent("Merchant", value: result.draft.merchant)
            LabeledContent("Total", value: Money.format(cents: result.draft.totalCents))
            LabeledContent("Items", value: "\(result.draft.lineItems.count)")
        }
        .navigationTitle("Review")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: onSave) }
        }
    }
}
