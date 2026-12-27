import Foundation
import SwiftData
import Combine

struct LedgerError: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum MoneyFormatter {
    static let india = Locale(identifier: "en_IN")

    static func string(_ amount: Decimal) -> String {
        let value = abs(rounded(amount))
        let places = NSDecimalNumber(decimal: value).stringValue.contains(".") ? 2 : 0
        let digits = value.formatted(.number.locale(india).precision(.fractionLength(places)))
        return (amount < 0 ? "−₹" : "₹") + digits
    }

    static func raw(_ amount: Decimal) -> String {
        NSDecimalNumber(decimal: amount).stringValue
    }

    static func rounded(_ amount: Decimal) -> Decimal {
        var source = amount, result = Decimal.zero
        NSDecimalRound(&result, &source, 2, .plain)
        return result
    }

    static func parse(_ input: String, allowZero: Bool = false) throws -> Decimal {
        var text = input.clean
        if text.hasPrefix("₹") { text = String(text.dropFirst()).clean }
        let pattern = #"^(?:[0-9]+|[0-9]{1,2}(?:,[0-9]{2})*,[0-9]{3}|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,2})?$"#
        guard text.count <= 25, text.range(of: pattern, options: .regularExpression) != nil,
              let value = Decimal(string: text.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")),
              valid(value, allowZero: allowZero)
        else { throw LedgerError("Enter a rupee amount with up to two decimal places.") }
        return value
    }

    static func valid(_ x: Decimal, allowZero: Bool = false) -> Bool {
        !x.isNaN && (allowZero ? x >= 0 : x > 0) && x < 1_000_000_000_000_000 && rounded(x) == x
    }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum EntryMode: String, CaseIterable, Identifiable {
    case expense = "Expense", income = "Income", transfer = "Transfer"
    var id: Self { self }
    var icon: String {
        switch self {
        case .expense: "arrow.up.right"
        case .income: "arrow.down.left"
        case .transfer: "arrow.left.arrow.right"
        }
    }
}

struct EntryDraft: Identifiable {
    var id = UUID()
    var editing: UUID?
    var mode: EntryMode = .expense
    var amount = ""
    var name = ""
    var wallet: UUID?
    var destination: UUID?
    var category: UUID?
    var pending = false
    var date = Date()
    var method = ""
    var notes = ""
}

struct PlanDraft: Identifiable {
    enum Style: String, CaseIterable { case emi = "EMI", subscription = "Subscription", fixed = "Fixed" }
    var id = UUID()
    var editing: UUID?
    var style: Style = .subscription
    var name = ""
    var amount = ""
    var wallet: UUID?
    var category: UUID?
    var day = Calendar.current.component(.day, from: .now)
    var frequency: FixedFrequency = .monthly
    var active = true
}

extension FixedFrequency {
    func monthly(_ amount: Decimal) -> Decimal {
        switch self {
        case .daily: amount * 365 / 12
        case .weekly: amount * 52 / 12
        case .monthly: amount
        case .annually: amount / 12
        }
    }
}

extension RecurringPayment {
    func nextDue(from now: Date = .now, calendar cal: Calendar = .current) -> Date {
        let today = cal.startOfDay(for: now)
        guard let month = cal.dateInterval(of: .month, for: today) else { return today }
        func due(_ start: Date) -> Date {
            let count = cal.range(of: .day, in: .month, for: start)?.count ?? 28
            return cal.date(byAdding: .day, value: min(count, max(1, dayOfMonth)) - 1, to: start) ?? start
        }
        let current = due(month.start)
        return current < today ? due(month.end) : current
    }
}

@MainActor
enum BudgetifyPersistence {
    static let schema = Schema([AccountGroup.self, Wallet.self, BudgetCategory.self, BudgetTransaction.self, RecurringPayment.self, FixedExpense.self])
    static var shared: Result<BudgetifyStore, Error> = Result { try open() }

    static func open(memory: Bool = false) throws -> BudgetifyStore {
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: memory, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        return try BudgetifyStore(container)
    }
}

@MainActor
final class BudgetifyStore: ObservableObject {
    private let container: ModelContainer
    private let db: ModelContext
    private(set) var groups: [AccountGroup] = []
    private(set) var wallets: [Wallet] = []
    private(set) var categories: [BudgetCategory] = []
    private(set) var transactions: [BudgetTransaction] = []
    private(set) var recurringPayments: [RecurringPayment] = []
    private(set) var fixedExpenses: [FixedExpense] = []
    private(set) var pairs: [UUID: [BudgetTransaction]] = [:]
    private var balances: [UUID: Decimal] = [:]
    private var undoRows: [TransactionDTO] = []
    @Published private(set) var revision = 0
    @Published var failure: String?
    @Published var openEntry = false
    @Published private(set) var receiptID = 0
    private(set) var receipt = ""
    func confirm(_ text:String) {
        receipt = text
        receiptID += 1
    }

    init(_ container: ModelContainer) throws {
        self.container = container
        db = container.mainContext
        db.autosaveEnabled = false
        if try db.fetchCount(FetchDescriptor<AccountGroup>()) == 0 {
            guard try db.fetchCount(FetchDescriptor<Wallet>()) == 0 else {
                throw LedgerError("Account groups could not be read. Your saved data has been left untouched.")
            }
            seed()
            try db.save()
        }
        try refresh()
    }

    private func seed() {
        let mine = UUID()
        let others = UUID()
        let work = UUID()
        [
            AccountGroup(id: mine, label: "Mine", colorHex: "00D2C8", symbol: "person.fill", sortOrder: 0),
            AccountGroup(id: others, label: "Others", colorHex: "8B5CF6", symbol: "person.2.fill", sortOrder: 1),
            AccountGroup(id: work, label: "Work", colorHex: "10D98A", symbol: "briefcase.fill", sortOrder: 2)
        ].forEach(db.insert)
        db.insert(Wallet(name: "Main Bank", colorHex: "00D2C8", symbol: "building.columns.fill", kind: .bank, groupID: mine))
        let defaults: [(String, String, String, CategoryType)] = [
            ("Food", "6D28D9", "fork.knife", .expense),
            ("Shopping", "8B5CF6", "bag.fill", .expense),
            ("Transport", "00D2C8", "car.fill", .expense),
            ("Housing", "A78BFA", "house.fill", .expense),
            ("Health", "EF5350", "heart.fill", .expense),
            ("Entertainment", "DE6192", "popcorn.fill", .expense),
            ("Other income", "089481", "plus.circle.fill", .income),
            ("Salary", "10D98A", "briefcase.fill", .income),
            ("EMIs", "6D28D9", "calendar.badge.clock", .recurring),
            ("Subscriptions", "8B5CF6", "play.rectangle.fill", .recurring),
            ("Other", "7BAABB", "ellipsis.circle.fill", .expense)
        ]
        defaults.forEach { db.insert(BudgetCategory(name: $0.0, colorHex: $0.1, symbol: $0.2, type: $0.3)) }
    }

    private func refresh() throws {
        let newGroups = try db.fetch(FetchDescriptor<AccountGroup>(sortBy: [SortDescriptor(\AccountGroup.sortOrder)]))
        let newWallets = try db.fetch(FetchDescriptor<Wallet>(sortBy: [SortDescriptor(\Wallet.createdAt)]))
        let newCategories = try db.fetch(FetchDescriptor<BudgetCategory>(sortBy: [SortDescriptor(\BudgetCategory.createdAt)]))
        let rows = try db.fetch(FetchDescriptor<BudgetTransaction>(sortBy: [SortDescriptor(\BudgetTransaction.createdAt, order: .reverse)]))
        let bills = try db.fetch(FetchDescriptor<RecurringPayment>())
        let fixed = try db.fetch(FetchDescriptor<FixedExpense>(sortBy: [SortDescriptor(\FixedExpense.name)]))
        var sums = Dictionary(uniqueKeysWithValues: newWallets.map { ($0.id, $0.initialBalance) })
        var index: [UUID: [BudgetTransaction]] = [:]
        for row in rows {
            if let transfer = row.transferID { index[transfer, default: []].append(row) }
            if row.status != .pending {
                sums[row.walletID, default: 0] += row.type == .income ? row.amount : -row.amount
            }
        }
        groups = newGroups
        wallets = newWallets
        categories = newCategories
        transactions = rows
        recurringPayments = bills.sorted { $0.nextDue() < $1.nextDue() }
        fixedExpenses = fixed
        balances = sums
        pairs = index
        revision += 1
    }

    func reload() {
        do { try refresh() } catch { failure = error.localizedDescription }
    }

    private func commit(undo: [TransactionDTO] = [], _ body: () throws -> Void) throws {
        do {
            try body()
            try db.save()
            undoRows = undo
        } catch {
            db.rollback()
            throw error
        }
        reload()
    }

    func attempt(_ operation: () throws -> Void) {
        do { try operation() } catch { failure = error.localizedDescription }
    }

    func wallet(_ id: UUID?) -> Wallet? { wallets.first { $0.id == id } }
    func group(for wallet: Wallet) -> AccountGroup? { groups.first { $0.id == wallet.groupID } }
    func category(_ id: UUID?) -> BudgetCategory? { categories.first { $0.id == id } }
    func balance(for wallet: Wallet) -> Decimal { balances[wallet.id] ?? wallet.initialBalance }
    func balance(for group: AccountGroup) -> Decimal {
        wallets.filter { $0.groupID == group.id }.reduce(Decimal.zero) { $0 + balance(for: $1) }
    }
    var grandTotal: Decimal { wallets.reduce(Decimal.zero) { $0 + balance(for: $1) } }
    var pendingIncome: Decimal { transactions.filter { $0.type == .income && $0.status == .pending }.total }
    var posted: [BudgetTransaction] { transactions.filter { !$0.isTransfer && $0.status != .pending } }
    func month(_ date: Date) -> [BudgetTransaction] {
        posted.filter { Calendar.current.isDate($0.createdAt, equalTo: date, toGranularity: .month) }
    }
    var monthNet: Decimal { monthIncome - monthExpense }
    var monthIncome: Decimal { month(.now).filter { $0.type == .income }.total }
    var monthExpense: Decimal { month(.now).filter { $0.type == .expense }.total }
    var todayExpense: Decimal { posted.filter { $0.type == .expense && Calendar.current.isDateInToday($0.createdAt) }.total }
    var commitments: Decimal {
        let bills = recurringPayments.filter(\.isActive).reduce(Decimal.zero) { $0 + $1.amount }
        let fixed = fixedExpenses.filter(\.isActive).reduce(Decimal.zero) { $0 + $1.frequency.monthly($1.amount) }
        return MoneyFormatter.rounded(bills + fixed)
    }
    var forecast: Decimal { grandTotal + pendingIncome - commitments }
    var history: [BudgetTransaction] { transactions.filter { $0.transferID == nil || $0.type == .expense } }
    func linked(_ row: BudgetTransaction) -> [BudgetTransaction] {
        if let key = row.transferID { return pairs[key] ?? [row] }
        return [row]
    }

    func draft(_ row: BudgetTransaction) -> EntryDraft {
        let legs = linked(row)
        let from = legs.first { $0.type == .expense } ?? row
        let to = legs.first { $0.type == .income }
        return EntryDraft(editing: row.id, mode: row.isTransfer ? .transfer : (row.type == .income ? .income : .expense),
                          amount: MoneyFormatter.raw(row.amount), name: row.isTransfer ? "" : row.title,
                          wallet: from.walletID, destination: row.isTransfer ? to?.walletID : nil,
                          category: row.categoryID, pending: row.status == .pending, date: row.createdAt,
                          method: row.isTransfer ? "" : row.paymentMethod ?? "", notes: row.notes ?? "")
    }

    func save(_ draft: EntryDraft) throws {
        let amount = try MoneyFormatter.parse(draft.amount)
        guard let account = wallet(draft.wallet) else { throw LedgerError("Choose an account.") }
        let old = transactions.first { $0.id == draft.editing }
        if draft.editing != nil && old == nil { throw LedgerError("This item no longer exists.") }
        let rows = old.map { linked($0) } ?? []
        let notes = draft.notes.clean.isEmpty ? nil : draft.notes.clean
        if draft.mode == .transfer {
            guard let to = wallet(draft.destination), account.id != to.id else { throw LedgerError("Select two different accounts.") }
            let previous = rows.reduce(Decimal.zero) { sum, item in
                guard item.walletID == account.id else { return sum }
                return sum + (item.type == .expense ? item.amount : -item.amount)
            }
            guard balance(for: account) + previous >= amount else { throw LedgerError("The source account has insufficient funds.") }
            guard let cat = categories.first(where: { $0.type == .expense && $0.name == "Other" }) ?? categories.first(where: { $0.type == .expense }) else { throw LedgerError("Create an expense category first.") }
            let key = old?.transferID ?? UUID()
            guard rows.isEmpty || (rows.count == 2 && old?.isTransfer == true) else { throw LedgerError("Both sides of a transfer are required.") }
            try commit {
                for kind in TransactionType.allCases {
                    let out = kind == .expense
                    let leg = rows.first { $0.type == kind } ?? BudgetTransaction(amount: amount, title: "", categoryID: cat.id, walletID: account.id, type: kind)
                    leg.walletID = out ? account.id : to.id
                    leg.title = out ? "Transfer to \(to.name)" : "Transfer from \(account.name)"
                    leg.transferID = key
                    leg.amount = amount
                    leg.createdAt = draft.date
                    leg.notes = notes
                    leg.paymentMethod = "Internal transfer"
                    leg.status = .received
                    if rows.isEmpty { db.insert(leg) }
                }
            }
        } else {
            guard old?.isTransfer != true else { throw LedgerError("Edit a transfer as a pair.") }
            let income = draft.mode == .income
            let type: TransactionType = income ? .income : .expense
            let options = categories.filter { $0.type == (income ? CategoryType.income : .expense) }
            let fallback = options.first { $0.name == (income ? "Other income" : "Other") } ?? options.first
            guard let cat = draft.category == nil ? fallback : options.first(where: { $0.id == draft.category })
            else { throw LedgerError("Choose a matching category.") }
            guard draft.method.clean != "Internal transfer" else { throw LedgerError("Use Transfer to move money between accounts.") }
            try commit {
                let row = old ?? BudgetTransaction(amount: amount, title: "", categoryID: cat.id, walletID: account.id, type: type)
                row.amount = amount
                row.title = draft.name.clean.isEmpty ? cat.name : draft.name.clean
                row.type = type
                row.walletID = account.id
                row.categoryID = cat.id
                row.status = income ? (draft.pending ? .pending : .received) : nil
                row.createdAt = draft.date
                row.notes = notes
                row.paymentMethod = draft.method.clean.isEmpty ? nil : draft.method.clean
                if old == nil { db.insert(row) }
            }
        }
    }

    func addTransactionFromShortcut(amount: Decimal, title: String?, categoryID: UUID?, walletID: UUID, type: TransactionType, notes: String?, date: Date) throws {
        try save(EntryDraft(mode: type == .income ? .income : .expense, amount: MoneyFormatter.raw(amount),
                            name: title ?? "", wallet: walletID, category: categoryID, date: date, notes: notes ?? ""))
    }

    func receive(_ row: BudgetTransaction) throws {
        guard row.status == .pending, row.type == .income else { return }
        try commit { row.status = .received; row.createdAt = .now }
    }

    func remove(_ row: BudgetTransaction) throws {
        let rows = linked(row)
        try commit(undo: rows.map(TransactionDTO.init(row:))) { rows.forEach { db.delete($0) } }
    }
    var canUndo: Bool { !undoRows.isEmpty }
    func dismissUndo() { undoRows = []; revision += 1 }
    func undo() throws {
        let rows = undoRows
        try commit { rows.forEach { db.insert($0.model) } }
    }

    func saveWallet(id: UUID?, name: String, opening: Decimal, kind: WalletKind, group: UUID?, color: String) throws {
        guard let group, groups.contains(where: { $0.id == group }), !name.clean.isEmpty,
              MoneyFormatter.valid(opening, allowZero: true) else { throw LedgerError("Enter an account name and opening balance.") }
        guard !wallets.contains(where: { $0.id != id && $0.groupID == group && $0.name.caseInsensitiveCompare(name.clean) == .orderedSame })
        else { throw LedgerError("This group already contains an account with that name.") }
        let symbol = kind == .card ? "creditcard.fill" : kind == .cash ? "banknote.fill" : "building.columns.fill"
        try commit {
            if let item = wallet(id) {
                item.name = name.clean; item.kind = kind; item.groupID = group
                item.initialBalance = opening; item.colorHex = color; item.symbol = symbol
            } else {
                db.insert(Wallet(name: name.clean, initialBalance: opening, colorHex: color, symbol: symbol, kind: kind, groupID: group))
            }
        }
    }

    func removeWallet(_ id: UUID) throws {
        guard let item = wallet(id), wallets.count > 1 else { throw LedgerError("Keep at least one account.") }
        guard !transactions.contains(where: { $0.walletID == id }), !recurringPayments.contains(where: { $0.walletID == id }),
              !fixedExpenses.contains(where: { $0.walletID == id }) else { throw LedgerError("Move this account’s transactions and plans first.") }
        try commit { db.delete(item) }
    }

    func saveLabel(id: UUID?, name: String, type: CategoryType?, symbol: String, color: String) throws {
        guard !name.clean.isEmpty else { throw LedgerError("Enter a name.") }
        if let type {
            guard !categories.contains(where: { $0.id != id && $0.type == type && $0.name.caseInsensitiveCompare(name.clean) == .orderedSame })
            else { throw LedgerError("This category already exists.") }
            try commit {
                if let cat = category(id) {
                    cat.name = name.clean; cat.symbol = symbol; cat.colorHex = color
                } else {
                    db.insert(BudgetCategory(name: name.clean, colorHex: color, symbol: symbol, type: type))
                }
            }
        } else {
            guard !groups.contains(where: { $0.id != id && $0.label.caseInsensitiveCompare(name.clean) == .orderedSame })
            else { throw LedgerError("This group already exists.") }
            try commit {
                if let group = groups.first(where: { $0.id == id }) {
                    group.label = name.clean; group.symbol = symbol; group.colorHex = color
                } else {
                    db.insert(AccountGroup(label: name.clean, colorHex: color, symbol: symbol, sortOrder: (groups.map(\.sortOrder).max() ?? 0) + 1))
                }
            }
        }
    }

    func removeLabel(_ id: UUID) throws {
        if let cat = category(id) {
            guard categories.filter({ $0.type == cat.type }).count > 1,
                  !transactions.contains(where: { $0.categoryID == id }),
                  !recurringPayments.contains(where: { $0.categoryID == id }),
                  !fixedExpenses.contains(where: { $0.categoryID == id }) else {
                throw LedgerError("Keep one category of each type. Reassign any entries and plans that use this category first.")
            }
            try commit { db.delete(cat) }
        } else if let group = groups.first(where: { $0.id == id }) {
            guard !wallets.contains(where: { $0.groupID == id }) else { throw LedgerError("Move this group’s accounts first.") }
            try commit { db.delete(group) }
        }
    }

    func savePlan(_ d: PlanDraft) throws {
        let amount = try MoneyFormatter.parse(d.amount)
        guard let account = wallet(d.wallet), let cat = category(d.category), cat.type != .income, !d.name.clean.isEmpty, (1...31).contains(d.day) else {
            throw LedgerError("Give this plan a name, account and category.")
        }
        try commit {
            if d.style == .fixed {
                let bill = fixedExpenses.first { $0.id == d.editing } ?? FixedExpense(name: d.name.clean, amount: amount, frequency: d.frequency, walletID: account.id, categoryID: cat.id)
                bill.name = d.name.clean; bill.amount = amount; bill.frequency = d.frequency
                bill.walletID = account.id; bill.categoryID = cat.id; bill.isActive = d.active
                if d.editing == nil { db.insert(bill) }
            } else {
                let kind: RecurringKind = d.style == .emi ? .emi : .subscription
                let bill = recurringPayments.first { $0.id == d.editing } ?? RecurringPayment(name: d.name.clean, amount: amount, dayOfMonth: d.day, walletID: account.id, categoryID: cat.id, kind: kind)
                bill.name = d.name.clean; bill.amount = amount; bill.dayOfMonth = d.day; bill.kind = kind
                bill.walletID = account.id; bill.categoryID = cat.id; bill.isActive = d.active
                if d.editing == nil { db.insert(bill) }
            }
        }
    }

    func removePlan(_ id: UUID) throws {
        try commit {
            if let item = recurringPayments.first(where: { $0.id == id }) { db.delete(item) }
            if let item = fixedExpenses.first(where: { $0.id == id }) { db.delete(item) }
        }
    }

    var snapshot: BudgetExport {
        BudgetExport(
            exportedAt: .now,
            accountGroups: groups.map { GroupDTO(id: $0.id, label: $0.label, colorHex: $0.colorHex, symbol: $0.symbol, sortOrder: $0.sortOrder) },
            wallets: wallets.map { WalletDTO(id: $0.id, name: $0.name, initialBalance: $0.initialBalance, colorHex: $0.colorHex, symbol: $0.symbol, kind: $0.kind, groupID: $0.groupID, createdAt: $0.createdAt) },
            categories: categories.map { CategoryDTO(id: $0.id, name: $0.name, colorHex: $0.colorHex, symbol: $0.symbol, type: $0.type, createdAt: $0.createdAt) },
            transactions: transactions.map { TransactionDTO(id: $0.id, amount: $0.amount, title: $0.title, categoryID: $0.categoryID, walletID: $0.walletID, type: $0.type, status: $0.status, paymentMethod: $0.paymentMethod, notes: $0.notes, transferID: $0.transferID, createdAt: $0.createdAt) },
            recurringPayments: recurringPayments.map { RecurringDTO(id: $0.id, name: $0.name, amount: $0.amount, dayOfMonth: $0.dayOfMonth, walletID: $0.walletID, categoryID: $0.categoryID, kind: $0.kind, isActive: $0.isActive, createdAt: $0.createdAt) },
            fixedExpenses: fixedExpenses.map { FixedDTO(id: $0.id, name: $0.name, amount: $0.amount, frequency: $0.frequency, walletID: $0.walletID, categoryID: $0.categoryID, isActive: $0.isActive, createdAt: $0.createdAt) }
        )
    }

    func restore(_ backup: BudgetExport, replace: Bool) throws {
        let source = try backup.checked()
        let accounts = Set(source.wallets.map(\.id))
        let labels = Set(source.categories.map(\.id))
        let families = Set(source.accountGroups.map(\.id))
        let entries = Set(source.transactions.map(\.id))
        let recurring = Set(source.recurringPayments.map(\.id))
        let fixed = Set(source.fixedExpenses.map(\.id))
        let oldGroups = Set(groups.map(\.id)), oldWallets = Set(wallets.map(\.id)), oldCategories = Set(categories.map(\.id))
        let oldEntries = Set(transactions.map(\.id)), oldRecurring = Set(recurringPayments.map(\.id)), oldFixed = Set(fixedExpenses.map(\.id))
        if !replace {
            let newEntries = source.transactions.filter { !oldEntries.contains($0.id) }
            var combined = snapshot
            combined.transactions += newEntries
            combined.wallets += source.wallets.filter { !oldWallets.contains($0.id) }
            combined.categories += source.categories.filter { !oldCategories.contains($0.id) }
            combined.accountGroups += source.accountGroups.filter { !oldGroups.contains($0.id) }
            combined.recurringPayments += source.recurringPayments.filter { !oldRecurring.contains($0.id) }
            combined.fixedExpenses += source.fixedExpenses.filter { !oldFixed.contains($0.id) }
            _ = try combined.checked()
        }
        // SwiftData upserts the unique UUIDs. Do not save between entity types.
        try commit {
            if replace {
                for x in transactions where !entries.contains(x.id) { db.delete(x) }
                for x in recurringPayments where !recurring.contains(x.id) { db.delete(x) }
                for x in fixedExpenses where !fixed.contains(x.id) { db.delete(x) }
                for x in wallets where !accounts.contains(x.id) { db.delete(x) }
                for x in categories where !labels.contains(x.id) { db.delete(x) }
                for x in groups where !families.contains(x.id) { db.delete(x) }
            }
            for x in source.accountGroups where replace || !oldGroups.contains(x.id) {
                db.insert(AccountGroup(id: x.id, label: x.label, colorHex: x.colorHex, symbol: x.symbol, sortOrder: x.sortOrder))
            }
            for x in source.wallets where replace || !oldWallets.contains(x.id) {
                db.insert(Wallet(id: x.id, name: x.name, initialBalance: x.initialBalance, colorHex: x.colorHex, symbol: x.symbol, kind: x.kind, groupID: x.groupID, createdAt: x.createdAt))
            }
            for x in source.categories where replace || !oldCategories.contains(x.id) {
                db.insert(BudgetCategory(id: x.id, name: x.name, colorHex: x.colorHex, symbol: x.symbol, type: x.type, createdAt: x.createdAt))
            }
            for x in source.transactions where replace || !oldEntries.contains(x.id) { db.insert(x.model) }
            for x in source.recurringPayments where replace || !oldRecurring.contains(x.id) {
                db.insert(RecurringPayment(id: x.id, name: x.name, amount: x.amount, dayOfMonth: x.dayOfMonth, walletID: x.walletID, categoryID: x.categoryID, kind: x.kind, isActive: x.isActive, createdAt: x.createdAt))
            }
            for x in source.fixedExpenses where replace || !oldFixed.contains(x.id) {
                db.insert(FixedExpense(id: x.id, name: x.name, amount: x.amount, frequency: x.frequency, walletID: x.walletID, categoryID: x.categoryID, isActive: x.isActive, createdAt: x.createdAt))
            }
        }
    }
}

extension Array where Element == BudgetTransaction {
    var total: Decimal { reduce(Decimal.zero) { $0 + $1.amount } }
}

extension TransactionDTO {
    init(row: BudgetTransaction) {
        self.init(id: row.id, amount: row.amount, title: row.title, categoryID: row.categoryID, walletID: row.walletID,
                  type: row.type, status: row.status, paymentMethod: row.paymentMethod, notes: row.notes, transferID: row.transferID, createdAt: row.createdAt)
    }

    var model: BudgetTransaction {
        BudgetTransaction(id: id, amount: amount, title: title, categoryID: categoryID, walletID: walletID, type: type,
                          status: status, paymentMethod: paymentMethod, notes: notes, transferID: transferID, createdAt: createdAt)
    }
}

extension BudgetExport {
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(self)
    }

    static func decoded(_ data: Data) throws -> Self {
        guard data.count <= 32_000_000 else { throw LedgerError("This backup exceeds 32 MB.") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Self.self, from: data).checked()
    }

    func checked() throws -> Self {
        let invalid = LedgerError("Incomplete backup. Check account references, transfer pairs and amounts. No changes were made.")
        var result = self
        let groups = Set(accountGroups.map(\.id)), accounts = Set(wallets.map(\.id)), labels = Set(categories.map(\.id))
        guard !wallets.isEmpty, groups.count == accountGroups.count, accounts.count == wallets.count,
              labels.count == categories.count, Set(transactions.map(\.id)).count == transactions.count,
              Set(recurringPayments.map(\.id) + fixedExpenses.map(\.id)).count == recurringPayments.count + fixedExpenses.count,
              accountGroups.allSatisfy({ !$0.label.clean.isEmpty && (0...1_000_000).contains($0.sortOrder) }),
              wallets.allSatisfy({ !$0.name.clean.isEmpty && groups.contains($0.groupID) && MoneyFormatter.valid($0.initialBalance, allowZero: true) }),
              categories.allSatisfy({ !$0.name.clean.isEmpty })
        else { throw invalid }
        func valid(_ wallet: UUID, _ category: UUID, _ amount: Decimal) -> Bool {
            accounts.contains(wallet) && labels.contains(category) && MoneyFormatter.valid(amount)
        }
        guard recurringPayments.allSatisfy({ (1...31).contains($0.dayOfMonth) && valid($0.walletID, $0.categoryID, $0.amount) }),
              fixedExpenses.allSatisfy({ valid($0.walletID, $0.categoryID, $0.amount) }) else { throw invalid }
        var pairs: [UUID: [TransactionDTO]] = [:]
        for i in result.transactions.indices {
            var t = result.transactions[i]
            guard valid(t.walletID, t.categoryID, t.amount), t.status != .pending || t.type == .income else { throw invalid }
            if t.paymentMethod == "Internal transfer", t.transferID == nil {
                let matches = result.transactions.indices.filter { j in
                    let other = result.transactions[j]
                    return other.transferID == nil && other.paymentMethod == t.paymentMethod && other.type != t.type &&
                           other.amount == t.amount && other.createdAt == t.createdAt && other.notes == t.notes
                }
                guard matches.count == 1, let index = matches.first else { throw invalid }
                t.transferID = t.id
                result.transactions[index].transferID = t.id
                result.transactions[i] = t
            }
            if let key = t.transferID { pairs[key, default: []].append(t) }
        }
        for pair in pairs.values {
            guard pair.count == 2, pair[0].type != pair[1].type, pair[0].walletID != pair[1].walletID,
                  pair[0].amount == pair[1].amount, pair.allSatisfy({ $0.status != .pending }) else { throw invalid }
        }
        return result
    }
}
