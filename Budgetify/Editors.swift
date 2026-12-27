import SwiftUI

struct WalletDraft: Identifiable {
    let id = UUID()
    var editing: UUID?
    var name = ""
    var opening = ""
    var group: UUID?
    var kind = WalletKind.bank
    var color = "177CE5"
    init(_ wallet: Wallet? = nil, group: UUID? = nil) {
        self.group = group
        if let wallet {
            editing = wallet.id; name = wallet.name; kind = wallet.kind
            opening = MoneyFormatter.raw(wallet.initialBalance); self.group = wallet.groupID; color = wallet.colorHex
        }
    }
}

struct AccountPicker: View {
    @EnvironmentObject private var store: BudgetifyStore
    let label: String
    @Binding var selection: UUID?
    var excluding: UUID?
    var body: some View {
        Picker(label, selection: $selection) {
            Text("Choose").tag(UUID?.none)
            ForEach(store.groups) { group in
                let items = store.wallets.filter { $0.groupID == group.id && $0.id != excluding }
                if !items.isEmpty {
                    Section(group.label) {
                        ForEach(items) { item in
                            Label(item.name, systemImage: item.symbol).tag(Optional(item.id))
                        }
                    }
                }
            }
        }
    }
}

struct DeleteAction: View {
    var title: String
    var detail: String
    var action: () -> Void
    @State private var confirmation = false
    var body: some View {
        Button(title, role: .destructive) { confirmation = true }
            .confirmationDialog(title + "?", isPresented: $confirmation, titleVisibility: .visible) {
                Button(title, role: .destructive, action: action)
                Button("Cancel", role: .cancel) {}
            } message: { Text(detail) }
    }
}

struct EntryEditor: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("lastAccount") private var lastAccount = ""
    @State private var d: EntryDraft
    @State private var failure: String?
    @State private var account: WalletDraft?
    @FocusState private var typing: Bool
    init(initial: EntryDraft) { _d = State(initialValue: initial) }

    private var moving: Bool { d.mode == .transfer }
    private var options: [BudgetCategory] { store.categories.filter { $0.type == (d.mode == .income ? CategoryType.income : .expense) } }
    private var ready: Bool {
        (try? MoneyFormatter.parse(d.amount)) != nil && d.wallet != nil && (!moving || d.destination != nil && d.destination != d.wallet)
    }
    private func target() {
        if store.wallet(d.destination) == nil || d.wallet == d.destination {
            d.destination = store.wallets.first { $0.id != d.wallet }?.id
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if d.editing == nil {
                    Section {
                        Picker("Entry type", selection: $d.mode) {
                            ForEach(EntryMode.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                    }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        Text("₹").foregroundStyle(.secondary)
                        TextField("0", text: $d.amount).keyboardType(.decimalPad).focused($typing)
                            .accessibilityLabel("Amount in rupees").minimumScaleFactor(0.5)
                    }
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold)).padding(.vertical, 5)
                    if !moving {
                        TextField(d.mode == .expense ? "What was it for?" : "Who paid you?", text: $d.name)
                    }
                    if d.mode == .income {
                        Toggle("Pending income", isOn: $d.pending)
                    }
                } footer: {
                    if !d.amount.isEmpty && (try? MoneyFormatter.parse(d.amount)) == nil {
                        Text("Enter an amount above ₹0 with up to two decimal places.")
                    } else if d.mode == .income && d.pending { Text("Your balance changes when you mark it received.") }
                }
                if !moving { categoryStrip }
                Section {
                    AccountPicker(label: moving ? "From" : "Account", selection: $d.wallet)
                    if moving {
                        if store.wallets.count < 2 {
                            Button("Add a Second Account", systemImage: "plus.circle") { account = WalletDraft() }
                        } else { AccountPicker(label: "To", selection: $d.destination, excluding: d.wallet) }
                    }
                    DatePicker("Date", selection: $d.date, in: ...Date.now)
                } footer: {
                    if let wallet = store.wallet(d.wallet) {
                        HStack { Text("Available"); Amount(store.balance(for: wallet)) }
                    }
                }
                Section {
                    if !moving { TextField("Payment method (optional)", text: $d.method) }
                    TextField("Notes (optional)", text: $d.notes, axis: .vertical).lineLimit(1...4)
                }
                if let key = d.editing {
                    Section {
                        if let row = store.transactions.first(where: { $0.id == key }), row.status == .pending {
                            Button("Mark Received Today", systemImage: "checkmark.circle") {
                                d.pending = false; d.date = .now
                                save()
                            }
                        }
                        DeleteAction(title: moving ? "Delete Transfer" : "Delete Entry", detail: moving ? "Both accounts will be updated." : "This will update your account balance.") {
                            do {
                                if let row = store.transactions.first(where: { $0.id == key }) { try store.remove(row) }
                                dismiss()
                            } catch { failure = error.localizedDescription }
                        }
                    }
                }
            }
            .navigationTitle(d.editing == nil ? "New entry" : "Edit \(d.mode.rawValue.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { FormBar(ready: ready, save: save) }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: d.mode) { _, _ in d.category = nil; d.pending = false; target() }
            .onChange(of: d.wallet) { _, _ in target() }
            .onAppear {
                if d.wallet == nil { d.wallet = store.wallet(UUID(uuidString: lastAccount))?.id ?? store.wallets.first?.id }
                target()
                if d.editing == nil && d.amount.isEmpty { typing = true }
            }
            .issue($failure)
            .sheet(item: $account, onDismiss: target) { AccountEditor(initial: $0) }
        }
    }

    var categoryStrip: some View {
        Section("Category") {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(options) { cat in
                        let selected = d.category == cat.id
                        Button {
                            withAnimation(reduced ? nil : .snappy) { d.category = selected ? nil : cat.id }
                        } label: {
                            VStack(spacing: 5) {
                                Medallion(icon: cat.symbol, color: Color(tone: cat.colorHex), size: 42)
                                    .overlay {
                                        if selected { Circle().stroke(Color.sea, lineWidth: 2) }
                                    }
                                Text(cat.name).font(.caption.weight(selected ? .bold : .regular)).lineLimit(2)
                                    .frame(minWidth: 62, maxWidth: size.isAccessibilitySize ? 170 : 98)
                            }.padding(.vertical, 4).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.scrollTargetLayout()
            }.scrollIndicators(.hidden).defaultScrollAnchor(.leading)
            if let current = store.category(d.category) {
                LabeledContent("Selected", value: current.name)
            }
        }
    }

    private func save() {
        do {
            try store.save(d)
            if let id = d.wallet { lastAccount = id.uuidString }
            dismiss()
        } catch { failure = error.localizedDescription }
    }
}

struct ColorChoices: View {
    @Binding var color: String
    let tones = ["177CE5", "069D91", "269C63", "804AD5", "E74F6D", "EA7821", "566379", "986238"]
    let names = ["Blue", "Teal", "Green", "Purple", "Pink", "Orange", "Slate", "Brown"]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 46))]) {
            ForEach(tones.indices, id: \.self) { i in
                Button { color = tones[i] } label: {
                    Circle().fill(Color(tone: tones[i])).frame(width: 34, height: 34)
                        .overlay { if tones[i] == color { Image(systemName: "checkmark").bold().foregroundStyle(.white) } }
                        .frame(width: 46, height: 46).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(names[i]).accessibilityAddTraits(color == tones[i] ? .isSelected : [])
            }
        }
    }
}

struct AccountEditor: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.dismiss) private var dismiss
    @State private var d: WalletDraft
    @State private var failure: String?
    @State private var label: LabelDraft?
    init(initial: WalletDraft) { _d = State(initialValue: initial) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Account name", text: $d.name)
                    Picker("Type", selection: $d.kind) { ForEach(WalletKind.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                    HStack {
                        Text("Opening balance")
                        Text("₹").foregroundStyle(.secondary)
                        TextField("0", text: $d.opening).multilineTextAlignment(.trailing).keyboardType(.decimalPad)
                            .accessibilityLabel("Opening balance in rupees")
                    }
                } footer: { Text("Transactions are added to this starting amount.") }
                Section {
                    Picker("Group", selection: $d.group) {
                        ForEach(store.groups) { Label($0.label, systemImage: $0.symbol).tag(Optional($0.id)) }
                    }
                    Button("New Group", systemImage: "folder.badge.plus") { label = LabelDraft() }
                }
                Section("Color") { ColorChoices(color: $d.color) }
                if let id = d.editing {
                    DeleteAction(title: "Delete Account", detail: "This removes the account and its opening balance.") {
                        do { try store.removeWallet(id); dismiss() } catch { failure = error.localizedDescription }
                    }
                }
            }
            .onAppear { if d.group == nil { d.group = store.groups.first?.id } }
            .navigationTitle(d.editing == nil ? "New account" : "Edit account").navigationBarTitleDisplayMode(.inline)
            .toolbar { FormBar(ready: !d.name.clean.isEmpty, save: save) }
            .sheet(item: $label) { LabelEditor(initial: $0) }
            .issue($failure)
        }
    }

    private func save() {
        do {
            let value = try MoneyFormatter.parse(d.opening.clean.isEmpty ? "0" : d.opening, allowZero: true)
            try store.saveWallet(id: d.editing, name: d.name, opening: value, kind: d.kind, group: d.group, color: d.color)
            dismiss()
        } catch { failure = error.localizedDescription }
    }
}

struct LabelDraft: Identifiable {
    var id = UUID()
    var editing: UUID?
    var type: CategoryType?
    var name = ""
    var symbol = "folder.fill"
    var color = "069D91"
}

struct LabelEditor: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.dismiss) private var dismiss
    @State private var d: LabelDraft
    @State private var failure: String?
    let symbols = ["folder.fill", "person.fill", "person.2.fill", "briefcase.fill", "fork.knife", "bag.fill", "car.fill", "house.fill", "heart.fill", "airplane", "cart.fill", "gift.fill", "bolt.fill", "book.fill", "gamecontroller.fill", "play.rectangle.fill", "bus.fill", "cup.and.saucer.fill", "tag.fill", "banknote.fill", "calendar", "pawprint.fill", "music.note", "tshirt.fill"]
    init(initial: LabelDraft) { _d = State(initialValue: initial) }
    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    Medallion(icon: d.symbol, color: Color(tone: d.color))
                    TextField("Name", text: $d.name)
                }
                if d.type != nil && d.editing == nil {
                    Picker("Type", selection: $d.type) { ForEach(CategoryType.allCases) { Text($0.title).tag(Optional($0)) } }
                }
                Section("Symbol") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))]) {
                        ForEach(symbols, id: \.self) { icon in
                            Button { d.symbol = icon } label: {
                                Image(systemName: icon).frame(width: 44, height: 44)
                                    .background(d.symbol == icon ? Color.sea.opacity(0.2) : Color.clear, in: .circle)
                            }.buttonStyle(.plain).accessibilityAddTraits(d.symbol == icon ? .isSelected : [])
                        }
                    }
                }
                Section("Color") { ColorChoices(color: $d.color) }
                if let id = d.editing {
                    DeleteAction(title: "Delete " + (d.type == nil ? "Group" : "Category"), detail: "Only unused items can be removed.") {
                        do { try store.removeLabel(id); dismiss() } catch { failure = error.localizedDescription }
                    }
                }
            }
            .navigationTitle((d.editing == nil ? "New " : "Edit ") + (d.type == nil ? "group" : "category"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { FormBar(ready: !d.name.clean.isEmpty) {
                do { try store.saveLabel(id: d.editing, name: d.name, type: d.type, symbol: d.symbol, color: d.color); dismiss() }
                catch { failure = error.localizedDescription }
            } }.issue($failure)
        }
    }
}

struct PlanEditor: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.dismiss) private var dismiss
    @State private var d: PlanDraft
    @State private var failure: String?
    init(initial: PlanDraft) { _d = State(initialValue: initial) }
    private var available: [BudgetCategory] { store.categories.filter { $0.type != .income } }
    private func pickDefault() {
        d.category = available.first { $0.name == (d.style == .emi ? "EMIs" : d.style == .fixed ? "Other" : "Subscriptions") }?.id ?? available.first?.id
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if d.editing == nil {
                        Picker("Plan type", selection: $d.style) {
                            ForEach(PlanDraft.Style.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                    }
                    TextField("Name", text: $d.name)
                    HStack { Text("₹"); TextField("Amount", text: $d.amount).keyboardType(.decimalPad) }
                }
                Section {
                    if d.style == .fixed {
                        Picker("Frequency", selection: $d.frequency) {
                            ForEach(FixedFrequency.allCases) { Text($0.title).tag($0) }
                        }
                    } else {
                        Stepper("Day of month · \(d.day)", value: $d.day, in: 1...31)
                    }
                    AccountPicker(label: "Account", selection: $d.wallet)
                    Picker("Category", selection: $d.category) {
                        ForEach(available) { Text($0.name).tag(Optional($0.id)) }
                    }
                    Toggle("Active", isOn: $d.active)
                } footer: { Text("Plans are estimates. They never debit an account automatically.") }
                if let id = d.editing {
                    DeleteAction(title: "Delete Plan", detail: "Recorded expenses will stay in Activity.") {
                        do { try store.removePlan(id); dismiss() } catch { failure = error.localizedDescription }
                    }
                }
            }
            .onAppear { if d.wallet == nil { d.wallet = store.wallets.first?.id }; if d.category == nil { pickDefault() } }
            .onChange(of: d.style) { _, _ in pickDefault() }
            .navigationTitle(d.editing == nil ? "New plan" : "Edit plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { FormBar(ready: !d.name.clean.isEmpty && !d.amount.clean.isEmpty) {
                do { try store.savePlan(d); dismiss() } catch { failure = error.localizedDescription }
            } }.issue($failure)
        }
    }
}
