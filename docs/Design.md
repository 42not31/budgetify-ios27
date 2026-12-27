# iPhone design review

Reviewed 27 December 2026. The primary device is an iPhone 13 on iOS 27.0.1. The goal is to read available funds and record an expense in one short visit, with optional details kept below the most common controls.

## Decisions and evidence

| Area | Decision and reason | How to verify |
| --- | --- | --- |
| Navigation | Wallet, Activity and Plans are stable destinations. Tapping the balance opens the accounts list. A standard sheet handles one edit. [Apple HIG for iOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-ios) and [tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars) informed the placement. | Use the native back gesture, tap the balance and dismiss a sheet. |
| Material | Liquid Glass appears on navigation and actions, including three buttons over a custom banknote pattern. The ledger uses grouped system backgrounds. [Apple materials guidance](https://developer.apple.com/design/human-interface-guidelines/materials) and [SwiftUI glass APIs](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views). | Scroll behind each bar in light and dark appearance. Check Increase Contrast and Reduce Transparency on hardware. |
| Motion | Opening accounts can zoom from the balance. A posted transaction updates numeric text. The Reduce Motion path omits custom zoom and numeric animation. | Toggle Reduce Motion and repeat a transfer. |
| Accessibility | Typography uses system styles. Amounts move under labels at accessibility sizes, labels supplement symbols, and income and expenses have signed amounts. [Apple accessibility guidance](https://developer.apple.com/design/human-interface-guidelines/accessibility). | Read the transaction list with VoiceOver, set a large text size and repeat the new-income flow. |
| Data and recovery | The application fails visibly if persistence cannot open. Edits commit together. Deletion of used accounts and categories is blocked. Transaction deletion can be undone before the next edit. Backups are checked before replacement. | Import a broken transfer pair, try deleting a used category and verify no rows are lost. |
| Platform | A SwiftUI App and WindowGroup own the scene lifecycle. The app uses iPhone device family 1 and the iOS 27.0 minimum for the patch release. [Apple SwiftUI life cycle](https://developer.apple.com/documentation/swiftui/migrating-to-the-swiftui-life-cycle), [Xcode requirements](https://developer.apple.com/xcode/system-requirements/). | Inspect the device Info.plist, binary and simulator launch. |

## Review limits

Source inspection and simulated states do not establish physical performance, VoiceOver reading order, or the behavior of launcher-specific storage and intent discovery. No third-party runtime framework is embedded. The production app starts with one zero-balance account, default groups and categories and no financial records.
