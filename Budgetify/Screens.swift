import SwiftUI
import UniformTypeIdentifiers

struct Accounts: View {
    @EnvironmentObject private var store: BudgetifyStore
    @State private var form: WalletDraft?
    @State private var label: LabelDraft?
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        List {
            ForEach(store.groups) { group in
                let accounts = store.wallets.filter { $0.groupID == group.id }
                Section {
                    ForEach(accounts) { item in
                        NavigationLink {
                            AccountDetail(id: item.id)
                        } label: {
                            HStack {
                                Medallion(icon: item.symbol, color: Color(tone: item.colorHex))
                                MoneyLine(title: item.name, caption: item.kind.title, value: store.balance(for: item))
                            }.padding(.vertical, 5)
                        }
                        .swipeActions { Button("Edit", systemImage: "pencil") { form = WalletDraft(item) }.tint(.blue) }
                    }
                    if accounts.isEmpty { Button("Add Account", systemImage: "plus") { form = WalletDraft(group: group.id) } }
                } header: {
                    let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                    layout {
                        Button {
                            label = LabelDraft(editing: group.id, name: group.label, symbol: group.symbol, color: group.colorHex)
                        } label: {
                            Label(group.label, systemImage: "pencil").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }.accessibilityLabel("Edit group \(group.label)")
                        Amount(store.balance(for: group)).font(.subheadline.bold())
                    }
                }
            }
        }
        .navigationTitle("Accounts")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("New Account", systemImage: "creditcard") { form = WalletDraft() }
                    Button("New Group", systemImage: "folder.badge.plus") { label = LabelDraft() }
                } label: { Label("Add", systemImage: "plus") }
            }
        }
        .sheet(item: $form) { AccountEditor(initial: $0) }
        .sheet(item: $label) { LabelEditor(initial: $0) }
    }
}

struct AccountDetail: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var form: WalletDraft?
    @State private var draft: EntryDraft?
    var body: some View {
        Group {
            if let item = store.wallet(id) {
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 14) {
                            Label(item.name, systemImage: item.symbol).font(.headline)
                            Amount(store.balance(for: item)).font(.largeTitle.bold())
                            QuickActions { mode in draft = EntryDraft(mode: mode, wallet: id) }
                        }
                        .padding(18).foregroundStyle(.white).environment(\.colorScheme, .dark)
                        .background { Fold(hue: Color(tone: item.colorHex)) }
                        .listRowInsets(EdgeInsets())
                    }
                    Section("Activity") {
                        let rows = store.transactions.filter { $0.walletID == id }
                        if rows.isEmpty { Text("No transactions yet").foregroundStyle(.secondary) }
                        ForEach(rows) { row in RowButton(row: row, draft: $draft) }
                    }
                }
                .navigationTitle(item.name).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Edit") { form = WalletDraft(item) } }
            } else { Color.clear }
        }
        .sheet(item: $form, onDismiss: { if store.wallet(id) == nil { dismiss() } }) { AccountEditor(initial: $0) }
        .sheet(item: $draft) { EntryEditor(initial: $0) }
    }
}

struct Plans: View {
    @EnvironmentObject private var store: BudgetifyStore
    @State private var form: PlanDraft?
    @State private var entry: EntryDraft?
    @AppStorage("conceal") private var concealed = false
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Monthly commitments").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Amount(store.commitments).font(.system(.largeTitle, design: .rounded, weight: .bold))
                    if !concealed && store.commitments > 0 {
                        let scheduled = store.recurringPayments.filter(\.isActive).reduce(Decimal.zero) { $0 + $1.amount }
                        let share = NSDecimalNumber(decimal: scheduled / store.commitments).doubleValue
                        GeometryReader { proxy in
                            Capsule().fill(Color.orange).overlay(alignment: .leading) {
                                Capsule().fill(Color.sea).frame(width: proxy.size.width * min(1, max(0, share)))
                            }
                        }.frame(height: 9).accessibilityHidden(true)
                        HStack {
                            Label("Scheduled", systemImage: "circle.fill").foregroundStyle(Color.sea)
                            Spacer()
                            Label("Fixed", systemImage: "square.fill").foregroundStyle(share < 1 ? Color.orange : Color.secondary)
                        }.font(.caption)
                    }
                }.padding(.vertical, 8)
                DisclosureGroup {
                    LabeledContent("Balance") { Amount(store.grandTotal) }
                    LabeledContent("Pending income") { Amount(store.pendingIncome, plus: true) }
                    LabeledContent("One month of plans") { Amount(-store.commitments) }
                    Text("An estimate from today’s balance, all pending income and one full month of active plans. Daily and weekly costs use 365 days and 52 weeks per year. Paid expenses aren’t matched to plans.")
                        .font(.footnote).foregroundStyle(.secondary)
                } label: { LabeledContent("Forecast") { Amount(store.forecast) } }
            }
            if store.recurringPayments.isEmpty && store.fixedExpenses.isEmpty {
                ContentUnavailableView {
                    Label("Plan ahead", systemImage: "calendar.badge.plus")
                } description: {
                    Text("Keep track of subscriptions, EMIs and regular expenses.")
                } actions: { Button("Add a Plan") { form = PlanDraft() }.buttonStyle(.glassProminent) }
                    .listRowBackground(Color.clear)
            }
            if !store.recurringPayments.isEmpty {
                Section("Monthly schedule") {
                    ForEach(store.recurringPayments) { item in
                        let d = PlanDraft(editing: item.id, style: item.kind == .emi ? .emi : .subscription, name: item.name,
                                          amount: MoneyFormatter.raw(item.amount), wallet: item.walletID, category: item.categoryID,
                                          day: item.dayOfMonth, active: item.isActive)
                        planRow(d, value: item.amount, due: item.nextDue(), caption: item.kind.title)
                    }
                }
            }
            if !store.fixedExpenses.isEmpty {
                Section("Fixed expenses") {
                    ForEach(store.fixedExpenses) { item in
                        let d = PlanDraft(editing: item.id, style: .fixed, name: item.name, amount: MoneyFormatter.raw(item.amount),
                                          wallet: item.walletID, category: item.categoryID, frequency: item.frequency, active: item.isActive)
                        planRow(d, value: item.amount, due: nil, caption: item.frequency.title)
                    }
                }
            }
        }
        .navigationTitle("Plans")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Add a plan", systemImage: "plus") { form = PlanDraft() } }
        }
        .sheet(item: $form) { PlanEditor(initial: $0) }
        .sheet(item: $entry) { EntryEditor(initial: $0) }
    }

    private func planRow(_ d: PlanDraft, value: Decimal, due: Date?, caption: String) -> some View {
        Button { form = d } label: {
            HStack(spacing: 12) {
                if let due, d.active {
                    VStack(spacing: 0) {
                        Text(due.formatted(.dateTime.month(.abbreviated)).uppercased()).font(.caption2.bold()).foregroundStyle(Color.sea)
                        Text(due.formatted(.dateTime.day())).font(.title3.bold())
                    }.frame(minWidth: 42)
                } else { Medallion(icon: d.active ? "repeat" : "pause.fill", color: d.active ? .orange : .gray) }
                MoneyLine(title: d.name, caption: (d.active ? caption : "Paused") + " · " + (store.wallet(d.wallet)?.name ?? ""), value: value)
            }.frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(d.active ? "Pause" : "Resume", systemImage: d.active ? "pause" : "play") {
                var updated = d; updated.active.toggle()
                store.attempt { try store.savePlan(updated) }
            }.tint(.indigo)
        }
        .contextMenu {
            Button("Record Expense", systemImage: "plus.circle") {
                let cat = store.category(d.category)
                entry = EntryDraft(amount: d.amount, name: d.name, wallet: d.wallet, category: cat?.type == .expense ? d.category : nil)
            }
            Button("Edit Plan", systemImage: "pencil") { form = d }
        }
    }
}

struct Categories: View {
    @EnvironmentObject private var store: BudgetifyStore
    @State private var label: LabelDraft?
    var body: some View {
        List {
            ForEach(CategoryType.allCases) { type in
                Section(type.title) {
                    ForEach(store.categories.filter { $0.type == type }) { category in
                        Button { label = LabelDraft(editing: category.id, type: category.type, name: category.name, symbol: category.symbol, color: category.colorHex) } label: {
                            HStack {
                                Medallion(icon: category.symbol, color: Color(tone: category.colorHex))
                                Text(category.name)
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.navigationTitle("Categories")
            .toolbar { Button("New category", systemImage: "plus") { label = LabelDraft(type: .expense, symbol: "tag.fill") } }
            .sheet(item: $label) { LabelEditor(initial: $0) }
    }
}

struct ArchiveFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct Preferences: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("theme") private var theme = "System"
    @AppStorage("conceal") private var hidden = false
    @State private var document: ArchiveFile?
    @State private var exporting = false
    @State private var importing = false
    @State private var backup: BudgetExport?
    @State private var problem: String?
    @State private var imported = false
    var body: some View {
        Form {
            Section {
                NavigationLink { Accounts() } label: { Label("Accounts and groups", systemImage: "rectangle.stack") }
                NavigationLink { Categories() } label: { Label("Categories", systemImage: "tag") }
            }
            Section {
                Picker("Appearance", selection: $theme) { ForEach(["System", "Light", "Dark"], id: \.self) { Text($0) } }
                Toggle("Hide amounts", isOn: $hidden)
            } footer: { Text("Hides amounts in overviews. Editors, Shortcuts and exported files still show values.") }
            Section {
                Button("Export Backup", systemImage: "square.and.arrow.up") {
                    do { document = try ArchiveFile(store.snapshot.encoded()); exporting = true }
                    catch { problem = error.localizedDescription }
                }
                Button("Import Backup", systemImage: "square.and.arrow.down") { importing = true }
                if imported { Label("Backup imported", systemImage: "checkmark.circle").foregroundStyle(Color.sea) }
            } footer: {
                Text("Your ledger stays on this device. Store the unencrypted JSON backup somewhere private before changing installations.")
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Budgetify-\(Date.now.ISO8601Format().prefix(10))") { result in
            if case let .failure(error) = result { problem = error.localizedDescription }
            document = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let length = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard length <= 32_000_000 else { throw LedgerError("This backup exceeds 32 MB.") }
                backup = try BudgetExport.decoded(Data(contentsOf: url))
            } catch {
                if (error as NSError).code != NSUserCancelledError { problem = error.localizedDescription }
            }
        }
        .sheet(isPresented: Binding(get: { backup != nil }, set: { if !$0 { backup = nil } })) {
            if let backup { RestorePreview(source: backup) { imported = true } }
        }
        .issue($problem)
    }
}

struct RestorePreview: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.dismiss) private var dismiss
    var source: BudgetExport
    var success: () -> Void
    @State private var confirm = false
    @State private var problem: String?
    var body: some View {
        NavigationStack {
            Form {
                Section("Backup contents") {
                    LabeledContent("Saved", value: source.exportedAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("Accounts", value: String(source.wallets.count))
                    LabeledContent("Entries", value: String(source.transactions.count))
                    LabeledContent("Plans", value: String(source.recurringPayments.count + source.fixedExpenses.count))
                }
                Section {
                    Button("Merge New Records") { apply(false) }
                } footer: { Text("Keeps existing records with matching IDs. Different IDs stay separate, even if names match.") }
                Section {
                    Button("Replace Current Ledger", role: .destructive) { confirm = true }
                } footer: { Text("For moving to a fresh install, replace the empty starter account with your backup.") }
            }
            .navigationTitle("Review backup").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .confirmationDialog("Replace all local records?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Replace Ledger", role: .destructive) { apply(true) }
            } message: { Text("This removes local entries that aren’t in the backup. Export a copy first.") }
            .issue($problem)
        }
    }

    private func apply(_ replace: Bool) {
        do { try store.restore(source, replace: replace); success(); dismiss() } catch { problem = error.localizedDescription }
    }
}
