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
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var size
    @AppStorage("lastAccount") private var lastAccount = ""
    @State private var d: EntryDraft
    @State private var failure: String?
    @State private var account: WalletDraft?
    @State private var more = false
    @State private var taps = 0
    @State private var invalid = 0
    @FocusState private var typing: Bool
    @Namespace private var selected
    init(initial: EntryDraft) { _d = State(initialValue: initial) }

    private var moving:Bool { d.mode == .transfer }
    private var accent:Color { moving ? .glow : d.mode == .expense ? .spent : .earned }
    private var options:[BudgetCategory] {
        store.categories.filter { $0.type == (d.mode == .income ? CategoryType.income : .expense) }
    }
    private var ready:Bool {
        (try? MoneyFormatter.parse(d.amount)) != nil && d.wallet != nil && (!moving || d.destination != nil && d.destination != d.wallet)
    }
    private var display:String {
        let pieces = d.amount.components(separatedBy:".")
        let n = Decimal(string:pieces.first ?? "") ?? 0
        let digits = n.formatted(.number.locale(MoneyFormatter.india).precision(.fractionLength(0)))
        return digits + (pieces.count == 2 ? "." + pieces[1] : "")
    }
    private var title:String {
        if d.editing != nil { return "Save changes" }
        if d.pending { return "Add pending income" }
        return moving ? "Transfer money" : d.mode == .income ? "Add income" : "Add expense"
    }
    private func target() {
        if store.wallet(d.destination) == nil || d.wallet == d.destination {
            d.destination = store.wallets.first { $0.id != d.wallet }?.id
        }
    }

    var body: some View {
        GeometryReader { g in
            let keyHeight = min(67, max(49, (g.size.height - 417)/4))
            ScrollView {
                VStack(spacing:16) {
                    HStack(spacing:12) {
                        Button { dismiss() } label: { Image(systemName:"xmark").frame(width:26,height:32) }
                            .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Close")
                        if d.editing == nil {
                            SwitchRail(titles:["Expense","Income","Move"], index:Binding(get:{
                                EntryMode.allCases.firstIndex(of:d.mode) ?? 0
                            },set:{ i in d.mode = EntryMode.allCases[i] }),color:accent)
                        } else {
                            Text("Edit \(d.mode.rawValue.lowercased())").font(.title3.bold()).frame(maxWidth:.infinity)
                            DeleteAction(title:"Delete",detail:moving ? "Both sides of the transfer will be removed." : "This entry will be removed from your account.") {
                                do {
                                    if let row = store.transactions.first(where: { $0.id == d.editing }) { try store.remove(row) }
                                    dismiss()
                                } catch { failure = error.localizedDescription }
                            }
                        }
                    }
                    VStack(spacing:4) {
                        HStack(alignment:.firstTextBaseline,spacing:5) {
                            Text("₹").font(.system(size:32,weight:.medium,design:.rounded)).foregroundStyle(accent)
                            Text(verbatim:display).font(.system(size:56,weight:.semibold,design:.rounded))
                                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.35)
                                .contentTransition(reduced ? .identity : .numericText())
                                .animation(reduced ? nil : .snappy(duration:0.19),value:d.amount)
                        }.frame(maxWidth:.infinity,minHeight:68)
                            .accessibilityElement(children:.ignore).accessibilityLabel("Amount, \(display) rupees")
                            .contextMenu {
                                Button("Clear amount",systemImage:"xmark.circle") { d.amount = "" }
                                Button("Paste amount",systemImage:"doc.on.clipboard") {
                                    if let text = UIPasteboard.general.string, let amount = try? MoneyFormatter.parse(text) {
                                        d.amount = MoneyFormatter.raw(amount)
                                    } else { failure = "Copy a valid amount first." }
                                }
                            }
                        if !moving {
                            TextField(d.mode == .income ? "Who paid you?" : "What was it for?",text:$d.name)
                                .multilineTextAlignment(.center).font(.headline).submitLabel(.done).focused($typing)
                                .frame(minHeight:34)
                        } else if let wallet = store.wallet(d.wallet) {
                            HStack { Text("Available"); Amount(store.balance(for:wallet)) }.font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.enter()
                    if moving { transferLine.enter(1) }
                    else { categoryStrip.enter(1) }
                    optionsLine
                    if more {
                        extra.transition(reduced ? .identity : .move(edge:.top).combined(with:.opacity))
                    }
                    if let key = d.editing,store.transactions.first(where: { $0.id == key })?.status == .pending {
                        Button("Mark received today",systemImage:"checkmark.circle") { d.pending = false; d.date = .now; save() }
                            .font(.headline).frame(minHeight:44)
                    }
                    if !typing { keypad(keyHeight).enter(2) }
                }.padding(.horizontal,18).padding(.top,21).padding(.bottom,10)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge:.bottom,spacing:0) {
                if typing {
                    HStack { Spacer(); Button("Done") { typing = false }.font(.headline).padding() }.background(.bar)
                } else {
                    Button(action:save) {
                        HStack {
                            Image(systemName:ready ? "checkmark.circle.fill" : d.mode.icon)
                                .contentTransition(.symbolEffect(.replace))
                            Text(title)
                        }.font(.headline).foregroundStyle(Color.paper).frame(maxWidth:.infinity,minHeight:39)
                    }.buttonStyle(.glassProminent).controlSize(.large)
                        .tint(accent).disabled(!ready).padding(.horizontal,18).padding(.vertical,8)
                        .background(Color.paper)
                }
            }
        }
        .background(RadialGradient(colors:[accent.opacity(0.15),Color.paper],center:.top,startRadius:0,endRadius:440).ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .animation(reduced ? nil : .smooth(duration:0.27),value:d.mode)
        .animation(reduced ? nil : .smooth(duration:0.25),value:typing)
        .sensoryFeedback(.selection,trigger:d.category)
        .sensoryFeedback(.warning,trigger:invalid)
        .onChange(of:d.mode) { _,_ in d.category = nil; d.pending = false; target() }
        .onChange(of:d.wallet) { _,_ in target() }
        .onAppear {
            if d.wallet == nil { d.wallet = store.wallet(UUID(uuidString:lastAccount))?.id ?? store.wallets.first?.id }
            target()
        }
        .issue($failure)
        #if targetEnvironment(simulator) && DEBUG
        .task {
            let args = ProcessInfo.processInfo.arguments
            guard args.contains("-tour") && args.contains("-previewData") else { return }
            let initial = store.grandTotal
            try? await Task.sleep(for:.milliseconds(900))
            for key in ["2","5","0"] {
                keyPress(key)
                try? await Task.sleep(for:.milliseconds(290))
            }
            withAnimation(.snappy) { d.category = options.first?.id }
            try? await Task.sleep(for:.milliseconds(530))
            withAnimation(.snappy) { d.category = options.first { $0.name == "Transport" }?.id }
            d.name = "Cab ride"
            try? await Task.sleep(for:.milliseconds(1200))
            save()
            precondition(store.grandTotal == initial - 250 && d.amount == "250")
            let result = URL.documentsDirectory.appending(path:"tour-entry.txt")
            try? "₹250 expense passed".write(to:result,atomically:true,encoding:.utf8)
        }
        #endif
        .sheet(item:$account,onDismiss:target) { AccountEditor(initial:$0) }
    }

    private var categoryStrip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing:7) {
                    ForEach(options) { cat in
                        let on = d.category == cat.id
                        let color = Color.token(cat)
                        Button {
                            withAnimation(reduced ? nil : .spring(duration:0.34,bounce:0.22)) {
                                d.category = on ? nil : cat.id
                                reader.scrollTo(cat.id,anchor:.center)
                            }
                        } label: {
                            VStack(spacing:7) {
                                Image(systemName:cat.symbol).font(.system(size:21,weight:.semibold))
                                    .symbolEffect(.bounce,value:on)
                                    .foregroundStyle(on ? Color.paper : color)
                                    .frame(width:46,height:46)
                                    .background {
                                        if on { Circle().fill(color).matchedGeometryEffect(id:"choice",in:selected) }
                                        else { Circle().fill(color.opacity(0.13)) }
                                    }
                                Text(cat.name).font(.caption.weight(.medium)).lineLimit(1)
                                    .foregroundStyle(on ? color : Color.primary)
                            }.frame(minWidth:66,minHeight:78)
                        }.id(cat.id).buttonStyle(Touch(scale:0.88)).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }.padding(.horizontal,3)
            }.scrollIndicators(.hidden)
                .onAppear { if let key = d.category { reader.scrollTo(key,anchor:.center) } }
        }
    }

    private func choose(_ id:Binding<UUID?>,to:Bool = false) -> some View {
        let current = store.wallet(id.wrappedValue)
        return Menu {
            ForEach(store.groups) { group in
                Section(group.label) {
                    ForEach(store.wallets.filter { $0.groupID == group.id && (!to || $0.id != d.wallet) }) { w in
                        Button(w.name,systemImage:w.symbol) { id.wrappedValue = w.id }
                    }
                }
            }
            Button("New account",systemImage:"plus") { account = WalletDraft() }
        } label: {
            HStack(spacing:6) {
                Image(systemName:current?.symbol ?? "plus.circle").foregroundStyle(accent)
                Text(current?.name ?? "Account").lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName:"chevron.down").font(.caption2)
            }.font(.subheadline.weight(.medium)).foregroundStyle(.primary).padding(.horizontal,12).frame(minHeight:44).surface(21)
        }
    }

    @State private var flips = 0
    private var transferLine: some View {
        HStack(spacing:7) {
            choose($d.wallet)
            if store.wallets.count > 1 {
                Button {
                    withAnimation(reduced ? nil : .spring(duration:0.35)) {
                        let temp = d.wallet; d.wallet = d.destination; d.destination = temp; flips += 1
                    }
                } label: {
                    Image(systemName:"arrow.left.arrow.right").rotationEffect(.degrees(reduced ? 0 : Double(flips)*180))
                        .frame(width:44,height:44)
                }.accessibilityLabel("Reverse transfer").sensoryFeedback(.selection,trigger:flips)
                choose($d.destination,to:true)
            } else {
                Button("Add account",systemImage:"plus.circle") { account = WalletDraft() }.font(.subheadline.bold())
            }
        }.frame(minHeight:70)
    }

    private var optionsLine: some View {
        HStack(spacing:9) {
            if !moving { choose($d.wallet) }
            if d.mode == .income {
                Button {
                    withAnimation(reduced ? nil : .snappy) { d.pending.toggle() }
                } label: {
                    Label(d.pending ? "Pending" : "Received",systemImage:d.pending ? "clock.fill" : "checkmark.circle.fill")
                        .font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.74)
                        .frame(minHeight:44).padding(.horizontal,9).surface(21)
                }.foregroundStyle(d.pending ? Color.spent : Color.earned)
            }
            if d.mode != .income {
                Text(Calendar.current.isDateInToday(d.date) ? "Today" : d.date.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength:0)
            Button {
                withAnimation(reduced ? nil : .snappy) { more.toggle() }
                if !more { typing = false }
            } label: {
                Image(systemName:more ? "chevron.up" : "slider.horizontal.3")
                    .contentTransition(.symbolEffect(.replace)).frame(width:45,height:44).surface(21)
            }.buttonStyle(Touch()).accessibilityLabel("Date, method and notes").accessibilityValue(more ? "Expanded" : "Collapsed")
        }
    }

    private var extra: some View {
        VStack(spacing:14) {
            DatePicker("Date",selection:$d.date,in:...Date.now)
            if !moving {
                Divider()
                TextField("Payment method",text:$d.method).focused($typing)
            }
            Divider()
            TextField("Notes",text:$d.notes,axis:.vertical).lineLimit(1...4).focused($typing)
        }.blockSurface()
    }
    private func keypad(_ height:CGFloat) -> some View {
        Grid(horizontalSpacing:9,verticalSpacing:8) {
            ForEach(0..<4,id:\.self) { row in
                GridRow {
                    ForEach(0..<3,id:\.self) { col in
                        let key = ["1","2","3","4","5","6","7","8","9",".","0","⌫"][row*3+col]
                        Button { keyPress(key) } label: {
                            Group {
                                if key == "⌫" { Image(systemName:"delete.left").font(.title2) }
                                else { Text(key).font(.system(size:28,weight:.medium,design:.rounded)) }
                            }.frame(maxWidth:.infinity,minHeight:height).surface(19)
                        }.buttonStyle(Touch(scale:0.87)).accessibilityLabel(key == "⌫" ? "Delete last digit" : key)
                    }
                }
            }
        }.sensoryFeedback(.impact(weight:.light,intensity:0.45),trigger:taps)
    }
    private func keyPress(_ key:String) {
        if key == "⌫" {
            if !d.amount.isEmpty { d.amount.removeLast() }
        } else if key == "." {
            guard !d.amount.contains(".") else { invalid += 1; return }
            d.amount = d.amount.isEmpty ? "0." : d.amount + "."
        } else {
            let parts = d.amount.components(separatedBy:".")
            if parts.last!.count >= (parts.count > 1 ? 2 : 15) { invalid += 1; return }
            d.amount = (d.amount == "0" ? "" : d.amount) + key
        }
        taps += 1
    }
    private func save() {
        guard ready else { invalid += 1; return }
        do {
            try store.save(d)
            if let id = d.wallet { lastAccount = id.uuidString }
            store.confirm(d.editing != nil ? "Changes saved" : moving ? "Transfer saved" : d.pending ? "Pending income saved" : "\(d.mode.rawValue) saved")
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
                HStack {
                    VStack(alignment:.leading,spacing:8) {
                        Label(d.name.isEmpty ? d.kind.title : d.name,systemImage:d.kind == .card ? "creditcard.fill" : d.kind == .bank ? "building.columns.fill" : "banknote.fill").font(.subheadline.bold())
                        Amount((try? MoneyFormatter.parse(d.opening,allowZero:true)) ?? 0).font(.system(.title,design:.rounded,weight:.bold))
                    }
                    Spacer()
                    Circle().fill(Color(tone:d.color)).frame(width:14,height:14).overlay { Circle().stroke(.white,lineWidth:2) }
                }.foregroundStyle(.white).padding(21).frame(minHeight:132)
                .background { Scenery(coast:d.kind == .bank,live:false).overlay(.black.opacity(0.33)) }
                .clipShape(.rect(cornerRadius:24)).listRowBackground(Color.clear).listRowInsets(EdgeInsets()).enter()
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
            .backdrop()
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
            store.confirm("Account saved")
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
            .backdrop()
            .navigationTitle(d.editing == nil ? "New plan" : "Edit plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { FormBar(ready: !d.name.clean.isEmpty && !d.amount.clean.isEmpty) {
                do { try store.savePlan(d); store.confirm("Plan saved"); dismiss() } catch { failure = error.localizedDescription }
            } }.issue($failure)
        }
    }
}
