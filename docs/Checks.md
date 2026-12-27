# Budgetify 3.0 · Build 5

[App source](https://github.com/42not31/budgetify-ios27/tree/79a571d4385daed1a9722fe5ba6a7bf257572041) · [Actions workflow run](https://github.com/42not31/budgetify-ios27/actions/runs/52152837195/attempts/2)

## Device package

The `Budgetify-iPhone` artifact contains `Budgetify.ipa`. The versioned download `Budgetify-3.0-Build5.ipa` contains the same bytes.

| Check | Result |
| --- | --- |
| Xcode and SDK | Xcode 27.1, iPhoneOS 27.1 |
| Operating system | iOS 27.0 minimum, including 27.0.1 |
| Device | iPhone family, arm64 iOS device executable |
| Bundle ID | `com.42not31.budgetify.ios27` |
| Signing | Unsigned, no provisioning profile |
| File size | 3,931,494 bytes |
| SHA-256 | `3535cc571adb343d0cb6852aadc7962a1f04f683acf6325a6291e67e050a08f0` |

The build checks the original 1024 × 1024 icon and validates its PNG checksums. The compiled iPhone icon was extracted and inspected. The release asset catalog contains the Summit and Coast landscapes. The archive and IPA passed separate integrity checks. The simulator's sample entries and walkthrough are compiled only in the Debug simulator configuration.

## Ledger tests

The [test program](../Checks/LedgerTests.swift) runs the same Swift ledger code on macOS with an in-memory SwiftData store. It passed these checks.

- Parse Indian currency grouping and display paise with two digits. Reject invalid amounts.
- Include card accounts and exclude pending income from available funds. Update the balance when a payment arrives.
- Create, edit, remove and undo both sides of a transfer. Refuse insufficient funds and transfers to the same account.
- Check a due date in leap-year February and a monthly equivalent of annual fixed costs.
- Protect linked categories and accounts. Round-trip a backup, merge the same data without duplicating records and reject incomplete transfers.

## Simulator checks

The device compile, packaging and ledger tests succeeded on [run 7](https://github.com/42not31/budgetify-ios27/actions/runs/52152837195/attempts/2). The simulator started Budgetify and captured the new and populated wallets on an iPhone 17e simulator with iOS 27.0, at 1170 × 2532 pixels. The screenshot command for Insights exceeded its timeout, so the run shows a failed simulator step after the device package was uploaded.

The first preview uses that build. The other previews come from [run 6](https://github.com/42not31/budgetify-ios27/actions/runs/52122938633), which exercised the account switcher and expense editor. Build 5 adjusts the save button contrast, chart sizing and light appearance. Sample balances use an in-memory store.

[Run 8](https://github.com/42not31/budgetify-ios27/actions/runs/52156053982) schedules the expense walkthrough ahead of the screenshot gallery. Only the simulator script changed between runs 7 and 8.

## Hardware verification

Physical iPhone 13 behavior on iOS 27.0.1, LiveContainer storage, Shortcuts discovery, VoiceOver reading order, haptics and device frame rate remain untested. Export a private JSON backup before changing an installation with real records.
