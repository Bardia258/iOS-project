# AI-Powered Receipt Manager & Bill Splitter

COMP 4977 iOS term project. Scan receipts, review the extracted purchases, and track spending against monthly budgets. Open a saved receipt to divide its items among people, optionally using on-device AI to suggest the assignments.

## Setup

1. On a Mac, install **Xcode 26 or later** with the **iOS 26 SDK and simulator runtime**. Xcode 26.0 requires macOS 15.6 or later. [Apple Xcode requirements](https://developer.apple.com/xcode/system-requirements/)
2. Open `ReceiptManager.xcodeproj` from the repository root. Xcode resolves the local package from `Packages/ReceiptKit`.
3. Select the **ReceiptManager** scheme and an **iOS 26 or later iPhone simulator**, then press **⌘R**. The simulator supports photo import and manual entry.
4. For an iPhone, select your team under **ReceiptManager → Signing & Capabilities** and choose the device as the run destination. Use an iPhone 15 Pro or Pro Max, or an iPhone 16 or newer with Apple Intelligence enabled and its model ready, to try both Foundation Models features. A compatible device and supported language and region are required for on-device AI. Vision OCR, basic receipt parsing, and manual splitting are available on other iPhones running iOS 26. [Apple Intelligence requirements](https://support.apple.com/en-us/121115)

## Build and test on a Mac

From the repository root, list the simulators and substitute an installed iOS 26 or later simulator UUID for `SIMULATOR_ID`.

```sh
xcrun simctl list devices available
xcodebuild -project ReceiptManager.xcodeproj -scheme ReceiptManager \
  -destination 'platform=iOS Simulator,id=SIMULATOR_ID' build
cd Packages/ReceiptKit
xcodebuild -list
xcodebuild -scheme ReceiptKit-Package \
  -destination 'platform=iOS Simulator,id=SIMULATOR_ID' test
```

`ReceiptKit-Package` is the package-wide scheme. Use it to run the OCR, extraction, splitter, and SQLite persistence tests. The existing live Foundation Models extraction tests skip when the model is unavailable. [Apple’s Swift package scheme documentation](https://developer.apple.com/documentation/xcode/creating-a-standalone-swift-package-with-xcode)

## Verify the app

1. Open **Receipts → + → Choose Photo**. On a booted simulator, you can add the bundled **restaurant test fixture** from the repository root with this command.

   ```sh
   xcrun simctl addmedia booted Packages/ReceiptKit/Tests/ReceiptKitTests/Resources/receipt-restaurant.png
   ```

2. Select the fixture. Check the loading states and the receipt review. Correct the merchant, items and totals if needed. For a deterministic manual run, enter **Harbourview Bistro** with the following values.

   | Item | Quantity | Unit price | Line total |
   | --- | ---: | ---: | ---: |
   | Classic Burger | 1 | 18.50 | 18.50 |
   | Fish Tacos | 1 | 16.00 | 16.00 |
   | Truffle Fries | 1 | 9.00 | 9.00 |
   | Lemonade | 2 | 4.50 | 9.00 |

   Use a subtotal of **52.50**, tax of **2.62**, tip of **9.45**, and total of **64.57**. Set the category to **Dining** and use today’s date to see the expense on the current dashboard.
3. Tap **Save**. Open the receipt and tap **Split this bill**. Add **You** and **Alex**. Select **You** for **“I” refers to**.
4. On a device with AI available, enter “I had the burger and one lemonade. Alex had the tacos and the other lemonade. Alex and I shared the fries.” Tap **Suggest Assignments with AI** and review the suggestions before applying. In **Items**, expand each item to adjust the people or to assign it entirely by hand. The fries should have both people checked. Each lemonade should have one person checked.
5. With extra tip at **0%**, check that **You** is assigned **33.82**, **Alex** is assigned **30.75**, and the bill total is **64.57**. Save and open the result under **Splits**. Check that an unassigned item blocks saving and try a shorter, ambiguous description to check the review and fallback.
6. Add a **Dining** budget in **Dashboard → Budgets**. Verify that the dashboard counts the receipt once. Fully quit and reopen the app and check that the receipt, split, budget, and preferences still appear. Deleting a split preserves its receipt. Deleting the receipt removes that expense from the dashboard and preserves any saved split.
7. Run the full flow with the document camera on an iPhone. Test permission denial and photo import. Disable Apple Intelligence and repeat, using the basic receipt parser and manual item assignment. Check the **Settings → How AI Works** screen, VoiceOver, and a large Dynamic Type size.

## How records and calculations work

- Each saved receipt is one personal expense for its full printed total. A split records who owes what without changing the expense or budget usage. Saved splits keep their reviewed assignments and totals if the receipt is later edited or deleted.
- Core Data stores receipts and items, budgets, and completed splits on the device. Settings uses UserDefaults for the split currency display and default extra tip. The selected currency labels new splits without converting amounts. Receipts and dashboards use the device’s locale.
- The receipt’s printed total must reconcile exactly with its items and any separately charged tax and gratuity. Swift allocates included charges only once. Extra tip is optional and can be entered as an amount or as a percentage of the price before tax and printed gratuity. Correct OCR discrepancies and apply separate discount lines to net item prices in **Edit Receipt** before splitting.
- The splitter supports up to 12 people and 200 units per receipt. AI suggestions use numbered references to existing units and people. Unclear items can remain unassigned until the user resolves them. All assignments can be edited manually.
