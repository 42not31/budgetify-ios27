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
                            VStack(alignment:.leading,spacing:25) {
                                HStack {
                                    Label(item.name,systemImage:item.symbol).font(.headline)
                                    Spacer()
                                    Text(item.kind.title).font(.caption.bold())
                                }
                                Amount(store.balance(for:item)).font(.system(.title,design:.rounded,weight:.bold))
                            }.foregroundStyle(.white).padding(19).frame(maxWidth:.infinity,alignment:.leading)
                                .background { Scenery(coast:item.kind == .bank,live:false).overlay(.black.opacity(0.36)) }
                                .overlay(alignment:.bottomTrailing) { Circle().fill(Color(tone:item.colorHex)).frame(width:12,height:12).overlay { Circle().stroke(.white,lineWidth:1.3) }.padding(22) }
                                .clipShape(.rect(cornerRadius:22)).enter()
                        }.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top:6,leading:0,bottom:6,trailing:2))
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
        .backdrop().navigationTitle("Accounts")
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
                            HStack {
                                ForEach(EntryMode.allCases) { mode in
                                    Button { draft = EntryDraft(mode:mode,wallet:id) } label: {
                                        VStack(spacing:5) {
                                            Image(systemName:mode.icon).font(.title3)
                                            Text(mode.rawValue).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                        }.frame(maxWidth:.infinity,minHeight:45)
                                    }.buttonStyle(.glass)
                                }
                            }
                        }
                        .padding(18).foregroundStyle(.white).environment(\.colorScheme, .dark)
                        .background { Scenery(coast:item.kind == .bank).overlay(.black.opacity(0.35)) }
                        .listRowInsets(EdgeInsets())
                    }
                    Section("Activity") {
                        let rows = store.transactions.filter { $0.walletID == id }
                        if rows.isEmpty { Text("No transactions yet").foregroundStyle(.secondary) }
                        ForEach(rows) { row in RowButton(row: row, draft: $draft) }
                    }
                }
                .backdrop().navigationTitle(item.name).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Edit") { form = WalletDraft(item) } }
            } else { Color.clear }
        }
        .sheet(item: $form, onDismiss: { if store.wallet(id) == nil { dismiss() } }) { AccountEditor(initial: $0) }
        .sheet(item: $draft) { EntryEditor(initial: $0) }
    }
}

struct Plans: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var form: PlanDraft?
    @State private var entry: EntryDraft?
    @State private var open = false
    @State private var selection:Int?
    @AppStorage("conceal") private var concealed = false
    private var active:[RecurringPayment] { store.recurringPayments.filter(\.isActive) }
    private var days:[Date] {
        (0..<31).compactMap { Calendar.current.date(byAdding:.day,value:$0,to:Calendar.current.startOfDay(for:.now)) }
    }
    private var scheduled:Decimal { active.reduce(Decimal.zero) { $0 + $1.amount } }

    var body: some View {
        List {
            VStack(alignment:.leading,spacing:19) {
                forecast.enter()
                if !active.isEmpty { calendar.enter(1) }
            }.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets())
            if store.recurringPayments.isEmpty && store.fixedExpenses.isEmpty {
                VStack(alignment:.leading,spacing:16) {
                    Text("What do you pay regularly?").font(.title3.bold())
                    ForEach(PlanDraft.Style.allCases,id:\.self) { style in
                        Button { form = PlanDraft(style:style) } label: {
                            HStack(spacing:13) {
                                Medallion(icon:style == .emi ? "creditcard.fill" : style == .fixed ? "house.fill" : "repeat",color:style == .emi ? .glow : style == .fixed ? .earned : .spent)
                                VStack(alignment:.leading,spacing:3) {
                                    Text(style == .fixed ? "Fixed expense" : style.rawValue).font(.headline)
                                    Text(style == .emi ? "Loan or instalment" : style == .fixed ? "Rent, insurance or daily costs" : "Streaming, apps or services").font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName:"plus.circle.fill").foregroundStyle(.secondary).font(.title2)
                            }.contentShape(Rectangle())
                        }.buttonStyle(Touch())
                    }
                }.padding(.vertical,12).enter(2).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            } else {
                if !store.recurringPayments.isEmpty {
                    Section {
                        let filtered = store.recurringPayments.filter { item in
                            guard let selection, days.indices.contains(selection) else { return true }
                            return item.isActive && Calendar.current.isDate(item.nextDue(),inSameDayAs:days[selection])
                        }
                        if filtered.isEmpty {
                            Button("Nothing due. Show all plans") { selection = nil }
                        }
                        ForEach(filtered) { item in
                            let d = PlanDraft(editing:item.id,style:item.kind == .emi ? .emi : .subscription,name:item.name,amount:MoneyFormatter.raw(item.amount),wallet:item.walletID,category:item.categoryID,day:item.dayOfMonth,active:item.isActive)
                            planRow(d,value:item.amount,due:item.nextDue(),caption:item.kind.title)
                        }.listRowBackground(Color.panel)
                    } header: {
                        Text(selection == nil ? "Monthly schedule" : "Selected day").font(.headline)
                    } footer: {
                        Text("Hold a plan to record a payment. Swipe to pause it.").font(.footnote)
                    }
                }
                if !store.fixedExpenses.isEmpty && selection == nil {
                    Section("Fixed expenses") {
                        ForEach(store.fixedExpenses) { item in
                            let d = PlanDraft(editing:item.id,style:.fixed,name:item.name,amount:MoneyFormatter.raw(item.amount),wallet:item.walletID,category:item.categoryID,frequency:item.frequency,active:item.isActive)
                            planRow(d,value:item.amount,due:nil,caption:item.frequency.title)
                        }.listRowBackground(Color.panel)
                    }
                }
            }
        }.backdrop()
            .navigationTitle("Plans")
            .toolbar {
                ToolbarItem(placement:.topBarTrailing) { Button("Add a plan",systemImage:"plus") { form = PlanDraft() } }
            }
            .sheet(item:$form) { PlanEditor(initial:$0) }
            .sheet(item:$entry) { EntryEditor(initial:$0) }
            #if targetEnvironment(simulator) && DEBUG
            .task {
                if ProcessInfo.processInfo.arguments.contains("-tour") {
                    try? await Task.sleep(for:.seconds(1))
                    withAnimation(.spring(duration:0.4)) { open = true }
                }
            }
            #endif
            .sensoryFeedback(.selection,trigger:selection)
            .onChange(of:store.revision) { _,_ in selection = nil }
    }

    private var forecast:some View {
        VStack(alignment:.leading,spacing:15) {
            Button {
                withAnimation(reduced ? nil : .spring(duration:0.42,bounce:0.12)) { open.toggle() }
            } label: {
                HStack(spacing:10) {
                    VStack(alignment:.leading,spacing:6) {
                        Text("Monthly commitments").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        Amount(store.commitments).font(.system(.largeTitle,design:.rounded,weight:.bold))
                    }
                    Spacer(minLength:0)
                    Image(systemName:"chevron.down").font(.headline).rotationEffect(.degrees(open ? 180 : 0))
                        .frame(width:42,height:42).background(.white.opacity(0.16),in:.circle)
                }.contentShape(Rectangle())
            }.buttonStyle(Touch())
            if open && !concealed && store.commitments > 0 {
                let share = min(1,max(0,NSDecimalNumber(decimal:scheduled/store.commitments).doubleValue))
                GeometryReader { g in
                    Capsule().fill(Color(tone:"FFB18E")).overlay(alignment:.leading) {
                        Capsule().fill(Color(tone:"82E9D6")).frame(width:g.size.width*share)
                    }
                }.frame(height:7)
            }
            if open {
                Group {
                    LabeledContent { Amount(scheduled) } label: { Label("Scheduled",systemImage:"circle.fill").foregroundStyle(Color(tone:"82E9D6")) }
                    LabeledContent { Amount(store.commitments - scheduled) } label: { Label("Other monthly costs",systemImage:"circle.fill").foregroundStyle(Color(tone:"FFB18E")) }
                    LabeledContent("Balance") { Amount(store.grandTotal) }
                    LabeledContent("Pending income") { Amount(store.pendingIncome,plus:true) }
                    Text("Estimate includes pending income and one full month of active plans, even if already paid. Daily and weekly costs use 365 days and 52 weeks per year.").font(.caption).foregroundStyle(.secondary)
                }.font(.subheadline)
            }
            Divider()
            LabeledContent("After plans") { Amount(store.forecast).bold() }.font(.subheadline.weight(.medium))
        }
        .foregroundStyle(.white).environment(\.colorScheme,.dark).padding(21)
        .background {
            GeometryReader { g in
                let h = max(g.size.width,g.size.height)
                Scenery(coast:true,live:false)
                    .frame(width:g.size.width,height:h)
                    .offset(y:(g.size.height-h)*0.62)
                    .frame(width:g.size.width,height:g.size.height,alignment:.top)
                    .overlay(LinearGradient(colors:[Color(tone:"06162F").opacity(0.91),Color(tone:"06162F").opacity(open ? 0.86 : 0.34)],startPoint:.leading,endPoint:.trailing))
            }
        }.clipShape(.rect(cornerRadius:28))
        .sensoryFeedback(.selection,trigger:open)
    }

    private var calendar:some View {
        VStack(spacing:8) {
            HStack {
                Text("Next 31 days").font(.headline)
                Spacer()
                if selection != nil { Button("Show all") { selection = nil }.font(.subheadline) }
            }
            ScrollView(.horizontal) {
                HStack(spacing:7) {
                    ForEach(Array(days.enumerated()),id:\.offset) { i,date in
                        let due = active.contains { Calendar.current.isDate($0.nextDue(),inSameDayAs:date) }
                        let chosen = selection == i
                        Button {
                            withAnimation(reduced ? nil : .spring(duration:0.33,bounce:0.23)) { selection = chosen ? nil : i }
                        } label: {
                            VStack(spacing:6) {
                                Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption2.weight(.medium))
                                Text(date.formatted(.dateTime.day())).font(.system(.headline,design:.rounded))
                                Circle().fill(due ? (chosen ? Color.paper : Color.spent) : Color.clear).frame(width:6,height:6)
                            }.foregroundStyle(chosen ? Color.paper : i == 0 ? Color.sea : Color.primary)
                            .frame(minWidth:46,minHeight:76).background(chosen ? Color.sea : Color.panel,in:.capsule)
                        }.buttonStyle(Touch()).accessibilityLabel(date.formatted(date:.complete,time:.omitted))
                            .accessibilityValue(due ? "Payment due" : "Nothing due")
                    }
                }
            }.scrollIndicators(.hidden)
        }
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
        }.buttonStyle(Touch())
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
        }.backdrop().navigationTitle("Categories")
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
    @AppStorage("theme") private var theme = "Dark"
    @AppStorage("seascape") private var seascape = false
    @AppStorage("stillSky") private var still = false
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
                HStack(spacing:12) {
                    ForEach([false,true],id:\.self) { sea in
                        Button { seascape = sea } label: {
                            ZStack(alignment:.bottomLeading) {
                                Scenery(coast:sea,live:false)
                                HStack {
                                    Text(sea ? "Coast" : "Summit").font(.caption.bold())
                                    Spacer()
                                    if sea == seascape { Image(systemName:"checkmark.circle.fill") }
                                }.foregroundStyle(.white).padding(9).background(.black.opacity(0.27))
                            }.frame(height:124).clipShape(.rect(cornerRadius:16))
                                .overlay { RoundedRectangle(cornerRadius:16).strokeBorder(sea == seascape ? Color.sea : .clear,lineWidth:2) }
                        }.buttonStyle(Touch()).accessibilityAddTraits(sea == seascape ? .isSelected : [])
                    }
                }.sensoryFeedback(.selection,trigger:seascape)
                Toggle("Still landscape",isOn:$still)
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
        .backdrop().navigationTitle("Settings")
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
