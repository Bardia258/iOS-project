import CoreGraphics
import Foundation
import ImageIO

/// Loads the PNGs in Tests/ReceiptKitTests/Resources (made by
/// Scripts/make-sample-images.swift) and makes blank test images.
enum TestImages {
    enum LoadError: Error { case missing(String), undecodable(String) }

    static func receipt(_ name: String) throws -> CGImage {
        guard let url = Bundle.module.url(forResource: name, withExtension: "png") else {
            throw LoadError.missing(name)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw LoadError.undecodable(name) }
        return image
    }

    static func blank(width: Int, height: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }
}
