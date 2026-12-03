// swift-tools-version: 6.2
// ReceiptKit holds Omar's half of the app (scanning, AI extraction, review,
// receipts, dashboard, budgets). It lives in a local package rather than the
// Xcode project so it merges cleanly and plugs into the app with one step.
import PackageDescription

let package = Package(
    name: "ReceiptKit",
    defaultLocalization: "en",
    // Foundation Models requires iOS 26.
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "ReceiptKit", targets: ["ReceiptKit"]),
    ],
    targets: [
        .target(
            name: "ReceiptKit",
            // Sample receipts (JSON) used by SwiftUI previews and tests.
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "ReceiptKitTests",
            dependencies: ["ReceiptKit"],
            // Sample receipt images for the Vision OCR integration tests.
            resources: [.process("Resources")]
        ),
    ]
)
