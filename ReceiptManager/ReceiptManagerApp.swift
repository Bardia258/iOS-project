import ReceiptKit
import ReceiptPersistence
import SwiftUI

@main
@MainActor
struct ReceiptManagerApp: App {
    @State private var store = CoreDataReceiptStore()

    var body: some Scene {
        WindowGroup {
            ReceiptManagerRoot(store: store)
        }
    }
}
