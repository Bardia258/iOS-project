# ReceiptKit: what has and hasn't been verified

Phases 0 to 7 were written on a Mac with macOS 14.4 and Xcode 15.4 (Swift 5.10,
iOS 17.5 simulator). The real package needs Xcode 26 (Swift 6.2, iOS 26), which
requires macOS 15.6 or later.

## How it was tested

The sources were copied into a scratch package with a temporary Swift 5.10 /
iOS 17 manifest, built with complete strict concurrency checking and warnings
treated as errors, and tested on the iOS 17.5 simulator: **140 tests, 0
failures**. These include real Vision OCR on three rendered receipt images and
OCR -> basic parser end to end.

## Never compiled

- `Sources/ReceiptKit/Extraction/FoundationModelsExtractor.swift` (inside
  `#if canImport(FoundationModels)`): the `@Generable` types, availability
  mapping, `prewarm()`, `respond(to:generating:options:)`, error mapping.
- `Tests/ReceiptKitTests/FoundationModelsExtractorTests.swift` (same guard).
- The real `Package.swift` (`swift-tools-version: 6.2`, `.iOS(.v26)`).
- Swift 6 language mode itself. Swift 5.10 with complete strict concurrency
  is close, but Swift 6.2 may flag a few more things (or fewer).

## Compiled, but not run or only partly tested

- **Foundation Models extraction quality** on real receipts. The fallback
  logic is tested with a fake model; the real model path is not.
- **Document camera** (`DocumentCameraView`): not available in the simulator.
- **Camera permission** prompt, the denied alert and its "Open Settings" link.
- **PhotosPicker** flow (the decoding after it is tested).
- **All SwiftUI screens**: package tests have no app host, so screens were
  only built and rendered off-screen to check that they don't crash. Nobody has
  tapped through them, checked layout, or tried VoiceOver and the largest
  Dynamic Type sizes.
- **Swift Charts** donut and bar charts: built, not seen.
- **Real receipt photos**: OCR was tested only on clean rendered images.

## Checklist once Xcode 26 is available

1. `cd Packages/ReceiptKit && xcodebuild test -scheme ReceiptKit -destination 'platform=iOS Simulator,name=iPhone 17'`
   and fix any Swift 6.2 / iOS 26 errors (expect the Foundation Models file to
   need small API fixes, if any).
2. On an Apple silicon Mac with Apple Intelligence on, check that
   `FoundationModelsExtractorTests` runs instead of skipping.
3. Open `ReceiptKitDemoRoot` in a preview or a test app and tap through:
   add (photo / manual), review, save, detail, edit, delete, dashboard, budgets.
4. On an iPhone 15 Pro or newer: scan real receipts with the document camera,
   with Apple Intelligence on and then off (fallback banner should appear).
5. VoiceOver and the largest accessibility text size on every screen.

## Needed at integration (app target)

- Info.plist: `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`.
- `CoreDataReceiptStore: ReceiptStore` mapping Receipt / LineItem / Budget.
- `.receiptKitDestinations { receipt in BillSplitterView(receipt: receipt) }`
  on each `NavigationStack`, and `.environment(ReceiptLibrary(store: ...))`.
- Partner's text in the marked section of `AIExplanationView`.
