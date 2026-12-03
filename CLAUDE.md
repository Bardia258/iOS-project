# Coding agent brief: receipt scanning, AI extraction and budgets

Paste everything below the line into your coding agent at the start of a session. You can also save it on your branch as `CLAUDE.md` or `AGENTS.md` so the agent rereads it every time.

---

## Who you are working for and what we are building

You are helping Omar build his half of a BCIT COMP4977 term project, due **Friday Dec 4, 2026**. It is a pair project. The app is an **AI-powered receipt manager and bill splitter for iOS**, written in Swift and SwiftUI in Xcode, using Apple's on-device AI frameworks.

- **Omar's half (your job):** receipt scanning with VisionKit, text recognition with Vision OCR, AI extraction and categorization with Apple Foundation Models, receipt review and editing, a budget dashboard with spending stats, and budget management.
- **Partner's half (do not build or edit):** the Foundation Models bill splitter ("I had the burger, my friend had the fries"), participants and item assignment, tax/tip/split math, Core Data persistence, history and settings.

The full plan the two of them agreed on is here: https://claude.ai/artifact/54GomAQKU1q2S75LKWcxzU. Where this brief and the plan differ, ask Omar.

## The grading rubric your code must satisfy

- Built in Xcode with Swift and SwiftUI, at least 3 screens, navigation with `NavigationStack`.
- Local persistence (the partner does Core Data).
- Clean, accessible UI: Dynamic Type, VoiceOver labels, never colour alone to signal state.
- Error handling and fallback behavior for every failure path.
- AI feature with a clear input (receipt photo), processing with an Apple framework (Vision + Foundation Models), and a meaningful output (itemized, categorized receipt).
- A visible in-app explanation ("How this AI feature works").
- A loading or progress indicator during AI work.

## How you must work

1. **Work only on Omar's branch**, `omar/receipt-scanning`. Never commit to `main`. Never force-push.
2. **One phase at a time.** At the end of each phase: build, run the tests, commit with the message given, push, then **stop and summarize** what you did, what you tested, and anything Omar must check on a real device. Wait for Omar before starting the next phase.
3. **Put all of Omar's code in a local Swift package**, `Packages/ReceiptKit`, not in the Xcode app project. Reason: the partner may create the `.xcodeproj` on `main`, and two people editing `project.pbxproj` causes painful merge conflicts. A package is just folders and Swift files, so it merges cleanly and plugs into the app later with one step.
4. **No Core Data inside ReceiptKit.** Omar's code talks to a `ReceiptStore` protocol over plain Swift structs. An in-memory store is used until integration, when a Core Data store that maps the partner's entities to these structs is added in the app target.
5. **Money is always `Int64` cents.** Never `Double` for stored amounts. Convert at the edges (parsing and display) with proper rounding.
6. **Swift 6, SwiftUI, `@Observable`, async/await.** No third-party dependencies. Run Vision and Foundation Models work off the main actor.
7. **Small, readable files.** Comment the non-obvious parts, because Omar has to explain this code in a report and a presentation.
8. If something in a phase is blocked (no device, no Apple Intelligence, an API differs from what you expect), say so clearly rather than faking it.

**Build and test command** (adjust the simulator name to one that exists, see `xcrun simctl list devices`):

```
cd Packages/ReceiptKit
xcodebuild test -scheme ReceiptKit -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Requirements and platform facts

- Deployment target **iOS 26** (Foundation Models needs it). Package `swift-tools-version: 6.2`, `platforms: [.iOS(.v26)]`.
- Foundation Models runs only on Apple Intelligence devices (iPhone 15 Pro or newer) with Apple Intelligence turned on, or in the simulator on an Apple silicon Mac with Apple Intelligence on. Always check `SystemLanguageModel.default.availability` and fall back to the basic parser when unavailable. Tests that need the model must skip themselves when it is unavailable.
- VisionKit's document camera does not run in the simulator. A `PhotosPicker` path is required for simulator testing and as a fallback.
- The app target will need `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription`. Note these for integration; the package cannot set them.

## Shared types (agreed with the partner, keep the names)

- `ReceiptCategory`: `String` raw-value enum, `CaseIterable`: groceries, dining, transport, shopping, entertainment, health, utilities, other. Each case has a display name and an SF Symbol.
- `ReceiptRecord`: id (UUID), merchant, date, subtotalCents, taxCents, tipCents, totalCents, category, imageData (optional), rawText, extractionMethod (`ai`, `basic`, `manual`), createdAt, lineItems.
- `LineItemRecord`: id, name, quantity (Int), unitPriceCents, totalCents, sortIndex.
- `BudgetRecord`: id, category (optional, nil = overall monthly budget), limitCents, period (`monthly` only), createdAt.
- `ReceiptDraft`: an editable value type the review screen works on, convertible to `ReceiptRecord`.
- `Route`: `Hashable` navigation enum, e.g. `.receiptDetail(UUID)`, `.budgets`, `.splitter(UUID)`. The `.splitter` case is the handoff to the partner's `BillSplitterView(receipt:)`.

These mirror the Core Data entities Receipt, LineItem and Budget that the partner will create with the same field names.

## Phases (one commit each)

### Phase 0: Branch and package scaffold

- `git checkout -b omar/receipt-scanning` from the up-to-date `main`.
- Create `Packages/ReceiptKit` with `Package.swift`, a `ReceiptKit` library target and a `ReceiptKitTests` test target.
- Folders: `Models/`, `Scanning/`, `Extraction/`, `Review/`, `Receipts/`, `Budgets/`, `Dashboard/`, `Shared/`, plus `Resources/SampleData/`.
- Add the shared types above, `Money.swift` (cents to localized currency string, string or decimal to cents with banker's rounding), and 3 sample receipts (grocery, restaurant with tax and tip, coffee shop) as fixtures used by previews and tests.
- Tests for Money conversion and rounding.
- Add a `.gitignore` for Xcode (DerivedData, xcuserdata, .build, .swiftpm user files).
- Commit: `Phase 0: add ReceiptKit package, shared models and sample data`

### Phase 1: Vision OCR service

- `OCRService` protocol: `func recognizeText(in images: [CGImage]) async throws -> OCRResult`.
- `VisionOCRService` using `VNRecognizeTextRequest` with `.accurate` recognition level and language correction on. `OCRResult` holds ordered lines (text, confidence, bounding box) and the joined text, top to bottom, across pages.
- Typed errors: no text found, image unreadable.
- Add 2 or 3 sample receipt images to test resources and an integration test that OCR finds the total line.
- Commit: `Phase 1: add Vision OCR service with tests`

### Phase 2: Basic parser and keyword categorizer (the fallback)

- `BasicReceiptParser`: pure Swift, no AI. Finds merchant (first meaningful line), date (common formats), line items (text followed by a price at the end of the line), and SUBTOTAL, TAX/GST/PST/HST, TIP, TOTAL lines.
- `KeywordCategorizer`: merchant and item keywords to `ReceiptCategory`, default `.other`.
- `ReceiptValidator`: flags when items do not sum to the subtotal, or subtotal + tax + tip does not equal the total (allow a 1 cent tolerance).
- Thorough unit tests using the sample OCR text. This path must be solid because the demo relies on it if the model is unavailable.
- Commit: `Phase 2: add fallback receipt parser, categorizer and validator`

### Phase 3: Foundation Models extraction

- `@Generable` structs for the extracted receipt and its items, with `@Guide` descriptions on each field. Ask the model for prices exactly as printed (decimal numbers) and convert to cents in Swift, because models are unreliable at arithmetic. Use a generable category enum that maps to `ReceiptCategory`, so the model can only choose a valid category.
- `FoundationModelsExtractor` using `LanguageModelSession` with clear instructions ("You extract data from receipt text. Use only values that appear in the text."). Cap input at about 3,000 characters (context window is about 4,096 tokens). Expose `prewarm()`.
- `ReceiptExtractionService` that checks availability, tries the model, and falls back to `BasicReceiptParser` on unavailability, `exceededContextWindowSize`, `guardrailViolation` or any other error. The result records which method was used and why, so the UI can show it.
- Run `ReceiptValidator` on the result either way.
- Tests: fallback path always; model path skipped when unavailable.
- Commit: `Phase 3: add Foundation Models extraction with fallback`

### Phase 4: Capture and processing screens

- `DocumentCameraView`: `UIViewControllerRepresentable` around `VNDocumentCameraViewController`, returning page images. Handle cancel and errors.
- `PhotosPicker` option for simulator and photo library.
- `ScanFlowModel` (`@Observable`) state machine: idle, capturing, reading text, extracting, categorizing, review(draft), failed(error).
- `ProcessingView` showing each named step with a `ProgressView` (rubric loading indicator). Failure states offer Retake and Enter Manually. Camera-permission denial shows an alert with a link to Settings.
- Call `prewarm()` when the scan flow opens.
- Commit: `Phase 4: add capture flow and AI processing screen`

### Phase 5: Review and edit screen, AI explanation

- `ReceiptReviewView` over a `ReceiptDraft`: merchant, date, category picker, editable line items (add, delete, reorder), subtotal, tax, tip, total, validation warning banner, "Extracted with the basic parser" banner when relevant, collapsible raw OCR text, Save and Cancel.
- `AIExplanationView` ("How this AI feature works"): camera, Vision OCR, on-device Foundation Model, your review; what it can get wrong; that nothing leaves the phone. Leave a clearly marked section for the partner to describe the splitter. Opened from an info button on review.
- VoiceOver labels and Dynamic Type checks.
- Commit: `Phase 5: add receipt review screen and AI explanation`

### Phase 6: Store, receipts list and detail

- `ReceiptStore` protocol (fetch, save, update, delete receipts; fetch, save, delete budgets) and `InMemoryReceiptStore` seeded with the sample receipts.
- `ReceiptsListView`: search, category filter, swipe to delete, + menu with Scan, Choose Photo, Enter Manually. Empty state.
- `ReceiptDetailView`: image, items, totals, Edit, and a **"Split this bill"** button that pushes `Route.splitter(id)`. Until integration, that route shows a placeholder view.
- Commit: `Phase 6: add receipt store protocol, list and detail screens`

### Phase 7: Dashboard and budgets

- `SpendingStats`: pure functions for month total, totals by category, spend by month, and budget usage. Unit tested.
- `DashboardView` with Swift Charts: `SectorMark` donut by category, `BarMark` spend by month, month total against the overall budget, recent receipts, over-budget warnings that use text and icon, not colour alone. Charts get accessibility labels. Empty state with a Scan button.
- `BudgetsView`: overall and per-category limits, progress bars, add and edit sheet, validation (limit greater than 0).
- A `ReceiptKitDemoRoot` view (a `TabView` with Dashboard and Receipts, each in its own `NavigationStack`) so Omar can run his whole half in a preview before integration.
- Commit: `Phase 7: add spending dashboard and budget management`
- Then open a pull request from `omar/receipt-scanning` to `main` for the partner to review.

### Phase 8: Integration (only after the partner's Xcode project and Core Data model are on `main`)

- Merge `main` into the branch. Add `Packages/ReceiptKit` to the app as a local package dependency.
- In the app target, write `CoreDataReceiptStore: ReceiptStore`, mapping Receipt, LineItem and Budget managed objects to the structs.
- Wire Omar's screens into the partner's root `TabView`, and route `.splitter(id)` to the partner's `BillSplitterView`.
- Add the camera and photo library usage descriptions. Test the full flow on a real iPhone: scan, review, save, see it in the dashboard, split it.
- Commit: `Phase 8: integrate ReceiptKit with Core Data and the bill splitter`

## Start now

Begin with Phase 0. Before writing code, read the repository, confirm the branch, and restate the phase in two or three lines so Omar can confirm.
