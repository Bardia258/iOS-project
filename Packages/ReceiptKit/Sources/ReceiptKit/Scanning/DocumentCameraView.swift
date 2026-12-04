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
    let onFinish: @MainActor (DocumentCameraOutcome) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    /// Receives VisionKit's delegate callbacks. UIKit always calls them on the
    /// main thread, but VisionKit's protocol isn't marked `@MainActor`, so the
    /// conformance is `@preconcurrency`: Swift treats the methods as main-actor
    /// code and checks at runtime that they really arrive on the main thread.
    @MainActor
    final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        let onFinish: @MainActor (DocumentCameraOutcome) -> Void

        init(onFinish: @escaping @MainActor (DocumentCameraOutcome) -> Void) {
            self.onFinish = onFinish
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            let images = (0..<scan.pageCount).compactMap { scan.imageOfPage(at: $0).cgImage }
            onFinish(images.isEmpty ? .failed("No pages were scanned.") : .scanned(images))
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            onFinish(.cancelled)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            onFinish(.failed(error.localizedDescription))
        }
    }
}
