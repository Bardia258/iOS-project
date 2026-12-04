# ReceiptKit: what has and hasn't been verified

## How it was tested

Updated 2026-12-03 on macOS 27.2.1 with **Xcode 27.2** (iOS 27.2 SDK), on an
M2 MacBook Air with Apple Intelligence on, using the iPhone 18 Pro simulator
(iOS 27.2). The real package (`swift-tools-version: 6.2`, `.iOS(.v26)`,
Swift 6 language mode) builds and tests:

**143 tests, 0 failures, 1 skipped.**

- Real Vision OCR on the three rendered receipt images, and OCR -> basic
  parser end to end, all pass.
- `FoundationModelsExtractorTests` ran against the **real on-device model**:
  the restaurant and coffee receipts extract correctly.
- The grocery AI test is **skipped in the simulator only**: Apple's safety
  filter (SensitiveContentAnalysisML) refuses that text there with
  "Simulator is not supported". The app correctly falls back to the basic
  parser. It needs a real device.
- The partner's `ReceiptManager` app (on `main`) was built with these fixes
  and run in the simulator: the tabs, screens and photo flow work.

Fixes needed for Xcode 27 / Swift 6.2 (in this branch):

- `DocumentCameraView`: `@MainActor` coordinator with a `@preconcurrency`
  VisionKit delegate conformance (Swift 6.2 rejected the old
  `MainActor.assumeIsolated` version).
- `FoundationModelsExtractor`: `GenerationOptions(sampling:)` is deprecated;
  now `samplingMode:` (back-deployed to iOS 26).
- `BasicReceiptParser`: iOS 27's Vision read "2 @ 1.99" as "2 a 1.99"; the
  quantity line now accepts "a" in that exact shape.

## Still needs a real iPhone (15 Pro or newer, Apple Intelligence on)

- **Document camera** (`DocumentCameraView`): not available in the simulator.
- **Camera permission** prompt, the denied alert and its "Open Settings" link.
- **AI extraction of the grocery receipt** and of real paper receipts.
- **Real receipt photos**: OCR was tested only on clean rendered images.
- Apple Intelligence on and then off: the basic-parser banner should appear.
- **VoiceOver** and the largest accessibility text size on every screen.

## Note for the app project (partner's file, on `main`)

`ReceiptManager.xcodeproj` needs `ONLY_ACTIVE_ARCH = YES` in its Debug build
settings. Without it, Xcode 27 also builds the app for x86_64, the package
modules are arm64 only, and the build fails with "Unable to resolve module
dependency: 'ReceiptKit'".

In Xcode 27 the Simulator app is now **DeviceHub**
(`Xcode.app/Contents/Applications/DeviceHub.app`).
