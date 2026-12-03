import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Prepares photos for OCR and storage, using ImageIO only (no UIKit), so it
/// is fast, thread-safe and testable.
public enum ImageNormalizer {

    /// Longest side after downscaling. Plenty for OCR on a receipt, and keeps
    /// memory and stored image size reasonable (a 48 MP photo is ~190 MB decoded).
    public static let maxPixelSize = 3_000

    /// Decodes photo data (HEIC, JPEG, PNG) into an upright, downscaled image.
    ///
    /// Phone photos are often stored sideways with an EXIF "rotate me" flag.
    /// Vision reads raw pixels, so we apply the rotation here
    /// (`kCGImageSourceCreateThumbnailWithTransform`) or OCR would see
    /// sideways text.
    public static func uprightImage(from data: Data, maxPixelSize: Int = maxPixelSize) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// JPEG for storing with the receipt. Quality 0.7 keeps text legible at a
    /// fraction of the size.
    public static func jpegData(from image: CGImage, quality: Double = 0.7) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image,
                                   [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
