# Design review for Budgetify 3

The home view uses a full-width landscape. It keeps balance, account name and actions in a stable location while the artwork changes with the selected account. The two original illustrations and icon ship inside the app.

| Interaction | What to look for |
| --- | --- |
| Swipe the balance | The selected account, balance, pager, daily totals and recent activity update together. The same selection is available in Insights. The account menu is an alternative to swiping. |
| Record an expense | The number changes with each key press. Category selection moves between symbols. The confirmation appears after the write succeeds. The keypad is accessible without a text keyboard. |
| Explore activity | Filters highlight the active selection. Search includes titles, notes, accounts and categories. Hold an entry for edit, repeat and pending actions. |
| Check spending | The category ring highlights a segment. The center shows the amount and share. Text rows remain available below the chart. The daily view supports scrubbing. |
| Plan ahead | Colored dots identify due dates. A day selection also changes the list of payments. The commitments panel expands to show the forecast calculation. |
| Adjust motion | Reduce Motion disables the custom entry movement, numeric transitions, zoom, scenery animation and most spring transitions. Still landscape separately pauses the stars and water. System controls retain platform behavior. |
| Check privacy | The eye obscures overview values and removes charts. The app puts a cover over the ledger when it enters the background. Neither feature locks the app. |

## Design references

- [Apple HIG on motion](https://developer.apple.com/design/human-interface-guidelines/motion), [materials](https://developer.apple.com/design/human-interface-guidelines/materials), [accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) and [tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars) informed placement, selection feedback and motion alternatives.
- [Walleto](https://dribbble.com/shots/26996824-Walleto-Mobile-Finance-App) and [Nomi](https://dribbble.com/shots/27288615-Nomi-Expense-Tracker-App) on Dribbble informed the glanceable balance, action hierarchy and category breakdown. [Dime](https://apps.apple.com/in/app/dime-budget-expense-tracker/id1635280255) informed the short entry flow. No screenshots or design assets from these products ship in Budgetify.
- [SwiftUI Liquid Glass](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views) informs the glass controls. Data uses opaque backgrounds and labeled amounts.
