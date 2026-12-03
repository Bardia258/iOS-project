#!/usr/bin/env swift
// Renders the sample receipts' raw text into PNG images for the OCR tests.
// Run on a Mac from Packages/ReceiptKit:   swift Scripts/make-sample-images.swift
//
// The images are synthetic (clean printed text), so they prove the Vision
// pipeline works end to end. Real, crumpled receipt photos still need testing
// on a device.
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Sample: Decodable { let merchant: String; let rawText: String }

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let json = root.appendingPathComponent("Sources/ReceiptKit/Resources/SampleData/sample-receipts.json")
let outDir = root.appendingPathComponent("Tests/ReceiptKitTests/Resources")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let samples = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: json))
let fileNames = ["receipt-grocery", "receipt-restaurant", "receipt-coffee"]
// A slight tilt on the last one, like a hand-held photo.
let rotations: [CGFloat] = [0, 0, 1.5]

let width = 640, margin: CGFloat = 40, lineHeight: CGFloat = 34
let font = CTFontCreateWithName("Menlo" as CFString, 22, nil)

/// Splits "BANANAS 1.47" into ("BANANAS", "1.47") so the price can be right-aligned
/// like a real till receipt. Lines without a trailing price stay whole.
func split(_ line: String) -> (String, String?) {
    let pattern = #"^(.*\S)\s+(-?\$?\d+[.,]\d{2}(?:\s+[A-Z]{1,2})?)$"#
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let m = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
          let left = Range(m.range(at: 1), in: line), let right = Range(m.range(at: 2), in: line)
    else { return (line, nil) }
    return (String(line[left]), String(line[right]))
}

func draw(_ text: String, x: CGFloat, y: CGFloat, alignRight: Bool, in ctx: CGContext) {
    let attributed = NSAttributedString(string: text, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.1, alpha: 1),
    ])
    let line = CTLineCreateWithAttributedString(attributed)
    let lineWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
    ctx.textPosition = CGPoint(x: alignRight ? x - lineWidth : x, y: y)
    CTLineDraw(line, ctx)
}

for (index, sample) in samples.enumerated() {
    let lines = sample.rawText.components(separatedBy: "\n")
    let height = Int(margin * 2 + lineHeight * CGFloat(lines.count))
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

    // Rotate around the centre for the tilted sample.
    ctx.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
    ctx.rotate(by: rotations[index] * .pi / 180)
    ctx.translateBy(x: -CGFloat(width) / 2, y: -CGFloat(height) / 2)

    for (i, line) in lines.enumerated() {
        let y = CGFloat(height) - margin - lineHeight * CGFloat(i + 1) + 8
        let (left, right) = split(line)
        draw(left, x: margin, y: y, alignRight: false, in: ctx)
        if let right { draw(right, x: CGFloat(width) - margin, y: y, alignRight: true, in: ctx) }
    }

    let url = outDir.appendingPathComponent("\(fileNames[index]).png")
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("Wrote \(url.lastPathComponent) (\(sample.merchant))")
}
