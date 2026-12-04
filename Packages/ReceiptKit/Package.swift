// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ReceiptKit",
    defaultLocalization: "en",
    // Foundation Models requires iOS 26.
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "ReceiptKit", targets: ["ReceiptKit"]),
        .library(name: "ReceiptPersistence", targets: ["ReceiptPersistence"]),
    ],
    targets: [
        .target(
            name: "ReceiptKit",
            // Sample receipts (JSON) used by SwiftUI previews and tests.
            resources: [.process("Resources")]
        ),
        .target(name: "ReceiptPersistence", dependencies: ["ReceiptKit"]),
        .testTarget(
            name: "ReceiptKitTests",
            dependencies: ["ReceiptKit", "ReceiptPersistence"],
            // Sample receipt images for the Vision OCR integration tests.
            resources: [.process("Resources")]
        ),
    ]
)
