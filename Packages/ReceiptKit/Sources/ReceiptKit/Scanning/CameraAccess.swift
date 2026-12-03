import AVFoundation
import VisionKit

/// Camera availability and permission. A protocol so the scan flow can be
/// tested without a camera or a permission prompt.
@MainActor
public protocol CameraAccess {
    /// False in the simulator and on devices without a camera.
    var isCameraAvailable: Bool { get }
    /// Asks for permission if not yet decided. Returns whether access is granted.
    func requestAccess() async -> Bool
}

/// The real camera, via AVFoundation and VisionKit.
///
/// The app target must add `NSCameraUsageDescription` to its Info.plist, or
/// iOS terminates the app when the camera is first used.
public struct SystemCameraAccess: CameraAccess {
    public init() {}

    public var isCameraAvailable: Bool {
        VNDocumentCameraViewController.isSupported
    }

    public func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }
}
