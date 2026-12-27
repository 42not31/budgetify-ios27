# Budgetify for iPhone

A personal, offline ledger for Indian rupees. Built with SwiftUI, SwiftData, Swift Charts and App Intents. The iPhone device target starts at iOS 27.0 to include 27.0.1. The reference layout is iPhone 13 in portrait. The app also adapts to landscape and Dynamic Type.

[Version 2.0.2 and verification](docs/Checks.md) · [Device build](https://github.com/42not31/budgetify-ios27/actions/runs/52076040840)

<img src="docs/Wallet.png" width="30%" alt="Light Wallet overview with the daily spending graph">
<img src="docs/Breakdown.png" width="30%" alt="Monthly review with the spending chart and category totals">
<img src="docs/Plans.png" width="30%" alt="Scheduled monthly costs in dark mode">

*Simulator previews use fictional entries. A new installation starts with a zero balance.*

## Getting started

- Open Wallet and tap Set Up Account to name your bank and set an opening balance. Tap the balance to manage bank, cash and card accounts and their groups.
- Use Expense, Income or Transfer. A pending income becomes available when you mark it received. This changes its posting date to today. Transfers have two linked records and one activity row. They never add to spending or income.
- Tap the monthly summary for daily spending. Select a bar to read a day, or tap a category for its transactions. In Activity, search, filter, swipe or long-press to repeat an entry.
- Add an EMI, subscription or fixed cost in Plans. A due day of 31 moves to the last day of shorter months. Long-press to record a payment. Recording an expense does not remove the plan. The forecast estimates one full month of costs, including costs already paid this month.
- Tap the eye to hide amounts in overviews. This is a visual convenience. It does not lock editing, exports or Shortcuts.

## Moving data

Export a JSON backup from the previous Wallet app before making changes. In Budgetify, go to Wallet → Settings → Import Backup. Review the counts. On a fresh installation choose Replace Current Ledger to avoid keeping a second starter account. Merging adds records with new IDs and keeps your local copies on conflicts. Same names with different IDs are separate accounts. A missing account, incomplete transfer pair or invalid amount blocks the import.

Backups contain cleartext financial data. Keep them out of this public repository. The app has no server, analytics, banking connection or payment capability. App data is kept in its installation container. Export before replacing or removing it. A third-party host may have different lifecycle, file access and Shortcuts behavior.

## Building

Open Wallet.xcodeproj in Xcode 27 and use the Wallet scheme. Run `bash scripts/device.sh` on an Apple silicon Mac with the iOS 27 SDK for an unsigned device package. This first runs the SwiftData checks in a temporary in-memory container and then verifies the arm64 executable, SDK, minimum OS and IPA structure. The output is `output/Budgetify.ipa`. No signing keys are used. The simulator checks use disposable fixtures compiled only in simulator Debug builds.

The [build workflow](https://github.com/42not31/budgetify-ios27/actions/workflows/iphone.yml) has read-only repository access. Its Budgetify-iPhone artifact includes the IPA and a checksum. The Simulator artifact is separate.

## Design and provenance

The data model, JSON interchange, App Intents and project configuration are adapted from [Wallet](https://github.com/jigsawsaw81-pixel/wallet-budgetify/tree/4d510ec94de1f59959c447350e5c6be08cc799f6). The ledger operations and SwiftUI views were rebuilt for Budgetify. See [checks](docs/Checks.md) for the build report.
