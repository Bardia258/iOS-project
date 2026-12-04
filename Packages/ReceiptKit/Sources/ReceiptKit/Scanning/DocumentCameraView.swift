import SwiftUI
import VisionKit

/// What the document camera returned.
public enum DocumentCameraOutcome: Sendable {
    /// One image per scanned page, already cropped and perspective-corrected
    /// by VisionKit.
    case scanned([CGImage])
    case cancelled
    case failed(String)
}

/// SwiftUI wrapper around VisionKit's document scanner, which finds the
/// receipt's edges, flattens it and lets the user scan several pages.
///
/// Not available in the simulator (`VNDocumentCameraViewController.isSupported`
/// is false there); the photo picker is the simulator path.
struct DocumentCameraView: UIViewControllerRepresentable {
    let onFinish: @MainActor @Sendable (DocumentCameraOutcome) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    /// Converts VisionKit's delegate callbacks to values the main actor can receive.
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let onFinish: @MainActor @Sendable (DocumentCameraOutcome) -> Void

        init(onFinish: @escaping @MainActor @Sendable (DocumentCameraOutcome) -> Void) {
            self.onFinish = onFinish
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            let images = (0..<scan.pageCount).compactMap { scan.imageOfPage(at: $0).cgImage }
            let outcome: DocumentCameraOutcome = images.isEmpty ? .failed("No pages were scanned.") : .scanned(images)
            finish(outcome)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            finish(.cancelled)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            finish(.failed(error.localizedDescription))
        }

        private func finish(_ outcome: DocumentCameraOutcome) {
            Task { @MainActor [onFinish] in
                onFinish(outcome)
            }
        }
    }
}
