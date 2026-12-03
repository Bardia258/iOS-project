import SwiftUI
import XCTest
@testable import ReceiptKit

/// Renders each screen once with `ImageRenderer` to catch crashes in view
/// code. When the SNAPSHOT_DIR environment variable is set (pass
/// TEST_RUNNER_SNAPSHOT_DIR to xcodebuild), the images are saved there for a
/// visual check. UIKit-backed views (ScrollView, List, Form) render blank in
/// ImageRenderer, so those snapshots only prove the body builds.
final class ViewSmokeTests: XCTestCase {

    @MainActor
    func render<V: View>(_ name: String, _ view: V, height: CGFloat = 1400) throws {
        let renderer = ImageRenderer(content: view.frame(width: 390, height: height))
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.uiImage, "\(name) did not render")
        XCTAssertGreaterThan(image.size.width, 0)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let png = image.pngData() {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    @MainActor
    func testProcessingScreens() throws {
        try render("processing-extracting", ProcessingView(step: .extracting, aiAvailability: .available), height: 700)
        try render("processing-basic", ProcessingView(step: .categorizing, aiAvailability: .unavailable(reason: "Off")), height: 700)
        try render("processing-failed", ProcessingView(step: .failed(.noTextFound), aiAvailability: .available), height: 700)
    }

    @MainActor
    func testExplanationScreen() throws {
        try render("ai-explanation", AIExplanationView(aiAvailability: .unavailable(reason: "Apple Intelligence is turned off in Settings.")),
                   height: 2000)
    }

    @MainActor
    func testReviewScreenBuilds() throws {
        let draft = ReceiptDraft(record: try XCTUnwrap(SampleData.grocery))
        // No NavigationStack: it needs an app host, which package tests don't have.
        try render("review", ReceiptReviewView(result: ReceiptExtractionResult(draft: draft),
                                               onSave: { _ in }, onCancel: {}))
    }

    @MainActor
    func testBanners() throws {
        try render("banners", VStack {
            BannerView(kind: .info, title: "Extracted by on-device AI", message: "Check before saving.", systemImage: "sparkles")
            BannerView(kind: .warning, title: "Total doesn't add up", message: "Details", systemImage: "exclamationmark.triangle.fill")
        }.padding(), height: 300)
    }

    @MainActor
    func testDashboardAndBudgetsBuild() throws {
        let library = ReceiptLibrary.demo()
        try render("dashboard", DashboardView().environment(library), height: 2400)
        try render("budgets", BudgetsView().environment(library))
        try render("receipts-list", ReceiptsListView().environment(library))
        try render("receipt-detail", ReceiptDetailView(receiptID: try XCTUnwrap(SampleData.restaurant).id).environment(library))
        try render("budget-rows", VStack(spacing: 20) {
            ForEach(SpendingStats().budgetUsage(library.budgets, receipts: library.receipts, month: Date())) {
                BudgetUsageRow(usage: $0)
            }
        }.padding(), height: 400)
    }

    func testMoneyFieldDisplayFormat() {
        XCTAssertEqual(Money.cents(from: MoneyField.display(1234)), 1234)
        XCTAssertEqual(Money.cents(from: MoneyField.display(0)), 0)
        XCTAssertEqual(Money.cents(from: MoneyField.display(123_456_789)), 123_456_789, "no grouping separators")
    }
}
