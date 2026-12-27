# Budgetify 2.0.2

[Source for build 3](https://github.com/42not31/budgetify-ios27/tree/d75a14153dea32609c9929a130064d39f4da21f5) · [GitHub Actions run 5](https://github.com/42not31/budgetify-ios27/actions/runs/52076040840)

## Device package

The file inside the Budgetify-iPhone artifact is `Budgetify.ipa`. The versioned download `Budgetify-2.0.2.ipa` contains the same bytes.

| Check | Result |
| --- | --- |
| Xcode and SDK | Xcode 27.1, iPhoneOS 27.1 |
| Operating system | iOS 27.0 minimum, including 27.0.1 |
| Platform | iPhone family, arm64 iOS device executable |
| Bundle ID | `com.42not31.budgetify.ios27` |
| Signing | Unsigned, no provisioning profile |
| File size | 2,303,386 bytes |
| SHA-256 | `ac216745645fae4bb88ddcf3e543b04dae6e7cc5cc4f0e75392f7a694185cb88` |

The build checks the original 1024 × 1024 icon and its PNG chunk checksums. The compiled iPhone icon was also extracted and visually inspected. The downloaded Actions archive and its inner IPA were checked against their separate digests. The simulator’s disposable ledger is excluded from the device build.

## Ledger

The [test program](../Checks/LedgerTests.swift) runs the actual store on macOS using in-memory SwiftData. It passed the following checks.

- Parse Indian currency grouping, reject invalid amounts and display fractional rupees with two digits.
- Include card accounts and exclude pending income from available funds. Update the balance when a payment arrives.
- Create, edit, remove and undo both sides of a transfer. Refuse insufficient funds and transfers to the same account.
- Check a monthly due date in leap-year February and the monthly equivalent of annual fixed costs.
- Protect linked categories and accounts. Round-trip a backup, merge the same data again without duplicating records and reject an incomplete transfer before changing the ledger.

## Interface

An iPhone 17e simulator on iOS 27.0 ran the Debug app at 1170 × 2532 pixels. The first simulator install timed out. The retry succeeded. The checks confirmed launch and captured screens for visual inspection, with synthetic records kept in memory.

- A fresh installation shows a zero balance and an account setup action.
- Wallet shows daily bars in light and dark appearances. The monthly breakdown and Wallet both report ₹2,547.50 spent in the fixture. The pending ₹6,000 remains outside the ₹47,452.50 balance.
- Activity groups entries by date. Plans shows ₹2,304 in monthly charges. At the accessibility extra-large size the three Wallet buttons stack vertically.
- The expense screenshot in this run still showed Wallet. [Run 3](https://github.com/42not31/budgetify-ios27/actions/runs/52073353910) captured the amount field, category selector and decimal keyboard. These runs did not perform a full end-to-end entry using taps.

## Checks that require a device

LiveContainer on a physical iPhone 13 with iOS 27.0.1 remains untested. Test host-specific file access, persistence between launches, Shortcuts discovery, VoiceOver navigation and performance on hardware. Export a private JSON backup before replacing or removing any installation that holds real data.
