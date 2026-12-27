# Budgetify 3 for iPhone

A personal offline ledger for Indian rupees. Swipe the balance to switch accounts, touch a chart to inspect spending and look ahead at the next 31 days of bills. Built with SwiftUI, Swift Charts and SwiftData for iOS 27, with the 6.1-inch iPhone 13 as the reference layout.

[Build checks](docs/Checks.md) · [Design notes](docs/Design.md) · [iPhone workflow](https://github.com/42not31/budgetify-ios27/actions/workflows/iphone.yml)

<img src="docs/Wallet.png" width="31%" alt="Wallet showing the mountain landscape and current balance">
<img src="docs/Account.png" width="31%" alt="A single account showing the coastal landscape">
<img src="docs/Expense.png" width="31%" alt="Expense editor with the category strip and number pad">

*The Wallet screen comes from build 5. The account and editor previews come from build 4. All entries shown are fictional. A new installation opens with a zero balance.*

## First run

1. Tap **Set opening balance** in Wallet to name your first account and enter the amount you have today. To bring over an existing ledger, use **Settings → Import Backup**.
2. Tap **Spend**, select a category and enter an amount. A title is optional. The sliders reveal date, payment method and notes. Hold the amount to clear or paste a value.
3. **Income** includes a pending option for money still owed to you. When it arrives, mark it received in Activity. **Transfer** moves money between accounts and keeps the two sides linked.
4. Use **Accounts** to add bank, cash or card accounts. The balance menu switches accounts without swiping. Change the landscape or pause the sky animation in Settings.

## Explore

- **Activity** lets you filter by status, date, category and account. Use search to find an entry. Hold a transaction to repeat it. A deleted transaction can be restored with Undo until the next edit.
- **Insights** starts with this month. Touch a segment of the ring to isolate a category or tap a category row to see its entries. Choose Daily and drag over the chart to inspect individual days. Totals exclude pending income and transfers.
- **Plans** groups EMIs, subscriptions and fixed costs. Tap a date to filter by upcoming payments. Hold a bill to record a payment and swipe to pause it. A day of 31 moves to the last day of shorter months. Plans are estimates and never move funds automatically. The forecast deducts a full month of active commitments, including bills already paid.
- The eye hides amounts in overviews. Editors, Shortcuts and backups still show values.

## Moving data

Export a JSON backup from the current installation before replacing or removing it. In Budgetify, go to Wallet → Settings → Import Backup. Review the counts. On a fresh installation choose Replace Current Ledger to avoid keeping a second starter account. Merging adds records with new IDs and keeps your local copies on conflicts. Same names with different IDs are separate accounts. A missing account, incomplete transfer pair or invalid amount blocks the import.

Backups contain cleartext financial data. Keep them out of this public repository. The app has no server, analytics, banking connection or payment capability. App data is kept in its installation container. Export before replacing or removing it. A third-party host may have different lifecycle, file access and Shortcuts behavior.

## Building

Open Wallet.xcodeproj in Xcode 27 and use the Wallet scheme. Run `bash scripts/device.sh` on an Apple silicon Mac with the iOS 27 SDK for an unsigned device package. This first runs the SwiftData checks in a temporary in-memory container and then verifies the arm64 executable, SDK, minimum OS and IPA structure. The output is `output/Budgetify.ipa`. No signing keys are used. The simulator checks use disposable fixtures compiled only in simulator Debug builds.

The [build workflow](https://github.com/42not31/budgetify-ios27/actions/workflows/iphone.yml) has read-only repository access. Its Budgetify-iPhone artifact includes the IPA and a checksum. The Simulator artifact is separate.

## Design and provenance

The data model, JSON interchange, App Intents and project configuration are adapted from [Wallet](https://github.com/jigsawsaw81-pixel/wallet-budgetify/tree/4d510ec94de1f59959c447350e5c6be08cc799f6). The ledger operations and SwiftUI views were rebuilt for Budgetify. See [the release checks](docs/Checks.md) for the build report.
