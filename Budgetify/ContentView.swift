import SwiftUI
import Charts

enum Page: String, Hashable { case wallet, activity, plans }

struct ContentView: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.scenePhase) private var phase
    @State private var page: Page = .wallet
    @State private var entry: EntryDraft?
    @State private var showSettings = false
    @State private var firstVisit = true

    var body: some View {
        TabView(selection: $page) {
            Tab("Wallet", systemImage: "wallet.pass.fill", value: Page.wallet) {
                NavigationStack {
                    Home(page: $page, draft: $entry)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Settings", systemImage: "gearshape") { showSettings = true }
                            }
                            ToolbarItem(placement: .topBarTrailing) {
                                NavigationLink { Accounts() } label: { Label("Accounts", systemImage: "rectangle.stack") }
                            }
                            ToolbarItem(placement: .topBarTrailing) { PrivacyButton() }
                        }
                }
            }
            Tab("Activity", systemImage: "list.bullet.rectangle", value: Page.activity) {
                NavigationStack { Activity(draft: $entry) }
            }
            Tab("Plans", systemImage: "calendar", value: Page.plans) {
                NavigationStack { Plans() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if store.canUndo {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 12) {
                        Button("Undo Delete", systemImage: "arrow.uturn.backward") {
                            store.attempt { try store.undo() }
                        }.buttonStyle(.glassProminent)
                        Button("Dismiss", systemImage: "xmark") { store.dismissUndo() }
                            .labelStyle(.iconOnly).buttonStyle(.glass)
                    }.controlSize(.large).padding(.vertical, 4)
                }
            }
        }
        .tint(Color.sea)
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(item: $entry) { item in EntryEditor(initial: item) }
        .sheet(isPresented: $showSettings) { NavigationStack { Preferences() } }
        .issue($store.failure)
        .onChange(of: phase) { _, state in if state == .active { store.reload() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in store.reload() }
        .onChange(of: store.openEntry, initial: true) { _, requested in
            if requested { entry = EntryDraft(); store.openEntry = false }
        }
        .onAppear {
            #if targetEnvironment(simulator) && DEBUG
            if firstVisit {
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-activity") { page = .activity }
                if args.contains("-plans") { page = .plans }
                if args.contains("-expense") { entry = EntryDraft() }
                firstVisit = false
            }
            #endif
        }
        .overlay {
            if phase == .background {
                Color(.systemBackground).ignoresSafeArea().overlay {
                    Image(systemName: "wallet.pass.fill").font(.largeTitle).foregroundStyle(Color.sea)
                }
            }
        }
    }
}

struct Home: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Binding var page: Page
    @Binding var draft: EntryDraft?
    @State private var setup: WalletDraft?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var source

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    NavigationLink {
                        if reduced { Accounts() }
                        else { Accounts().navigationTransition(.zoom(sourceID: "balance", in: source)) }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 5) {
                                Text("Total balance")
                                Image(systemName: "chevron.right").font(.caption.bold())
                            }.font(.subheadline.weight(.medium))
                            Amount(store.grandTotal).font(.system(.largeTitle, design: .rounded, weight: .bold))
                            Text(store.wallets.count == 1 ? store.wallets[0].name : "\(store.wallets.count) accounts")
                                .font(.subheadline).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .matchedTransitionSource(id: "balance", in: source)
                    .accessibilityHint("View accounts and opening balances")
                    QuickActions { mode in draft = EntryDraft(mode: mode) }.padding(.top, 19)
                }
                .foregroundStyle(.white)
                .padding(20)
                .background { Fold() }
                .clipShape(.rect(cornerRadius: 29))
                .environment(\.colorScheme, .dark)
                .shadow(color: Color(tone: "003750").opacity(0.15), radius: 10, y: 5)
                if store.transactions.isEmpty && store.wallets.count == 1 && store.grandTotal == 0,
                   let first = store.wallets.first {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Start with your balance", systemImage: "building.columns").font(.headline)
                        Text("Name your first account and enter what’s in it today. You can also restore a backup from Settings.")
                            .foregroundStyle(.secondary).font(.subheadline)
                        Button("Set Up Account") { setup = WalletDraft(first) }.buttonStyle(.borderedProminent)
                    }.frame(maxWidth: .infinity, alignment: .leading).blockSurface()
                } else {
                    NavigationLink { MonthReview() } label: { MonthSnapshot() }
                        .buttonStyle(.plain)
                    if store.pendingIncome > 0 {
                        NavigationLink { PendingList() } label: {
                            HStack {
                                Medallion(icon: "clock.fill", color: .orange)
                                MoneyLine(title: "Pending income", caption: "Excluded from balance", value: store.pendingIncome)
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                            }.blockSurface()
                        }.buttonStyle(.plain)
                    }
                }
                let recent = Array(store.history.prefix(5))
                if !recent.isEmpty {
                    VStack(spacing: 9) {
                        HStack {
                            Text("Recent activity").font(.title3.bold())
                            Spacer()
                            Button("See All") { page = .activity }.frame(minHeight: 44)
                        }
                        VStack(spacing: 0) {
                            ForEach(recent) { row in
                                if row.id != recent.first?.id { Divider().padding(.leading, 52) }
                                RowButton(row: row, draft: $draft).padding(.vertical, 9)
                            }
                        }.padding(.vertical, -8).blockSurface()
                    }
                }
                if store.commitments > 0 {
                    Button { page = .plans } label: {
                        HStack {
                            Medallion(icon: "calendar", color: .purple)
                            MoneyLine(title: "Monthly plans", caption: "Estimated commitments", value: store.commitments)
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }.blockSurface()
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 30)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Wallet")
        .sheet(item: $setup) { AccountEditor(initial: $0) }
    }
}

struct MonthSnapshot: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.dynamicTypeSize) private var size
    @AppStorage("conceal") private var hidden = false
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(Date.now.formatted(.dateTime.month(.wide))).font(.headline)
                Spacer()
                if !size.isAccessibilitySize { Text("Breakdown").font(.subheadline).foregroundStyle(.secondary) }
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }
            let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                metric("Income", "arrow.down.left.circle.fill", .sea, store.monthIncome)
                metric("Spending", "arrow.up.right.circle.fill", .orange, store.monthExpense)
            }
            if !hidden && store.monthExpense > 0 { SpendChart(date: .now, rows: store.month(.now), compact: true).frame(height: 46) }
        }.blockSurface().contentShape(Rectangle())
    }

    private func metric(_ name: String, _ icon: String, _ color: Color, _ amount: Decimal) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: icon).foregroundStyle(color)
                Text(name).foregroundStyle(.secondary)
            }.font(.subheadline)
            Amount(amount).font(.title3.bold())
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SpendChart: View {
    let date: Date
    let rows: [BudgetTransaction]
    var compact = false
    @State private var selected: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var sums: [Decimal] {
        let cal = Calendar.current
        var data = Array(repeating: Decimal.zero, count: cal.range(of: .day, in: .month, for: date)?.count ?? 31)
        for t in rows where t.type == .expense {
            data[cal.component(.day, from: t.createdAt) - 1] += t.amount
        }
        return data
    }
    var body: some View {
        let data = sums
        let high = max(1, NSDecimalNumber(decimal: data.max() ?? 0).doubleValue)
        if compact {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(data.indices, id: \.self) { i in
                    let amount = NSDecimalNumber(decimal: data[i]).doubleValue
                    Capsule()
                        .fill(amount > 0 ? Color.sea : Color.secondary.opacity(0.28))
                        .frame(maxWidth: .infinity)
                        .frame(height: amount > 0 ? max(4, 46 * CGFloat(amount / high)) : 3)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .animation(reduced ? nil : .smooth(duration: 0.32), value: data)
            .accessibilityHidden(true)
        } else {
            VStack(alignment: .leading) {
                if let selected, data.indices.contains(selected - 1) {
                    HStack { Text("Day \(selected)"); Amount(data[selected - 1]) }.font(.subheadline.bold())
                } else { Text("Daily spending").font(.subheadline.bold()) }
                Chart(data.indices, id: \.self) { i in
                    let total = NSDecimalNumber(decimal: data[i]).doubleValue
                    BarMark(x: .value("Day", i + 1), y: .value("Spent", total), width: .fixed(6))
                        .cornerRadius(3)
                        .foregroundStyle(selected == i + 1 ? Color.orange : Color.sea)
                        .accessibilityLabel("Day \(i + 1)")
                        .accessibilityValue(MoneyFormatter.string(data[i]))
                }
                .chartYScale(domain: 0...high)
                .chartYAxis(.hidden)
                .chartXScale(domain: 0...(data.count + 1))
                .chartXAxis { AxisMarks(values: [1, 7, 14, 21, data.count]) }
                .chartXSelection(value: $selected)
                .frame(height: 146)
                .animation(reduced ? nil : .smooth(duration: 0.32), value: data)
            }
            .onChange(of: date) { _, _ in selected = nil }
        }
    }
}

struct MonthReview: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("conceal") private var hidden = false
    @State private var offset = 0
    @State private var draft: EntryDraft?
    var body: some View {
        let month = Calendar.current.date(byAdding: .month, value: offset, to: .now) ?? .now
        let rows = store.month(month)
        let cost = rows.filter { $0.type == .expense }
        let groups = Dictionary(grouping: cost, by: \.categoryID)
        let sorted = groups.keys.sorted { (groups[$0]?.total ?? 0) > (groups[$1]?.total ?? 0) }
        List {
            Section {
                HStack {
                    Button("Previous month", systemImage: "chevron.left") { offset -= 1 }.frame(width: 44, height: 44)
                    Spacer()
                    Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                    Spacer()
                    Button("Next month", systemImage: "chevron.right") { offset += 1 }.disabled(offset == 0).frame(width: 44, height: 44)
                }.labelStyle(.iconOnly).buttonStyle(.borderless)
                LabeledContent("Income") { Amount(rows.filter { $0.type == .income }.total) }
                LabeledContent("Spending") { Amount(cost.total) }
                LabeledContent("Net change") { Amount(rows.filter { $0.type == .income }.total - cost.total, plus: true).bold() }
                if !hidden { SpendChart(date: month, rows: rows).padding(.vertical, 8) }
            } footer: { Text("Settled entries only. Transfers and pending income are excluded.") }
            Section("Spending by category") {
                if cost.isEmpty { Text("No spending this month").foregroundStyle(.secondary) }
                ForEach(sorted, id: \.self) { key in
                    let cat = store.category(key)
                    let items = groups[key] ?? []
                    NavigationLink {
                        CategoryDetail(category: key, month: month)
                    } label: {
                        HStack {
                            Medallion(icon: cat?.symbol ?? "tag.fill", color: Color(tone: cat?.colorHex ?? "009799"))
                            MoneyLine(title: cat?.name ?? "Other", caption: hidden ? "" : (items.total / cost.total).formatted(.percent.precision(.fractionLength(0))), value: items.total)
                        }
                    }
                }
            }
        }.navigationTitle("Monthly review").navigationBarTitleDisplayMode(.inline)
    }
}

struct CategoryDetail: View {
    @EnvironmentObject private var store: BudgetifyStore
    let category: UUID
    let month: Date
    @State private var draft: EntryDraft?
    var body: some View {
        List(store.month(month).filter { $0.categoryID == category && $0.type == .expense }) { row in
            RowButton(row: row, draft: $draft)
        }.navigationTitle(store.category(category)?.name ?? "Expenses")
            .sheet(item: $draft) { EntryEditor(initial: $0) }
    }
}

struct PendingList: View {
    @EnvironmentObject private var store: BudgetifyStore
    @State private var draft: EntryDraft?
    var body: some View {
        let waiting = store.transactions.filter { $0.status == .pending }
        List(waiting) { row in
            RowButton(row: row, draft: $draft)
        }.navigationTitle("Pending income")
            .overlay { if waiting.isEmpty { ContentUnavailableView("All caught up", systemImage: "checkmark.circle") } }
            .sheet(item: $draft) { EntryEditor(initial: $0) }
    }
}

struct RowButton: View {
    @EnvironmentObject private var store: BudgetifyStore
    let row: BudgetTransaction
    @Binding var draft: EntryDraft?
    var body: some View {
        let transfer = row.isTransfer
        let pending = row.status == .pending
        let cat = store.category(row.categoryID)
        let name = store.wallet(row.walletID)?.name ?? "Account"
        let incoming = row.type == .income
        let other = store.linked(row).first { $0.id != row.id }
        let counterpart = store.wallet(other?.walletID)?.name ?? "Account"
        let route = incoming ? "\(counterpart) → \(name)" : "\(name) → \(counterpart)"
        let caption = transfer ? route : name + " · " + row.createdAt.formatted(.dateTime.day().month(.abbreviated))
        Button { draft = store.draft(row) } label: {
            HStack(spacing: 12) {
                Medallion(icon: transfer ? "arrow.left.arrow.right" : (pending ? "clock.fill" : cat?.symbol ?? "tag.fill"),
                          color: transfer ? .blue : pending ? .orange : Color(tone: cat?.colorHex ?? "00856A"))
                MoneyLine(title: transfer ? "Transfer" : row.title, caption: (pending ? "Pending · " : "") + caption,
                          value: transfer || incoming ? row.amount : -row.amount, plus: incoming && !transfer && !pending,
                          ink: pending || transfer ? .secondary : incoming ? .sea : .primary)
            }.frame(minHeight: 46).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Edit entry")
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if pending { Button("Received", systemImage: "checkmark") { store.attempt { try store.receive(row) } }.tint(Color.sea) }
            Button("Edit", systemImage: "pencil") { draft = store.draft(row) }.tint(.blue)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Delete", systemImage: "trash", role: .destructive) { store.attempt { try store.remove(row) } }
        }
        .contextMenu {
            Button("Edit", systemImage: "pencil") { draft = store.draft(row) }
            if pending { Button("Mark Received", systemImage: "checkmark") { store.attempt { try store.receive(row) } } }
            Button("Repeat", systemImage: "plus.square.on.square") {
                var next = store.draft(row)
                next.editing = nil; next.date = .now
                draft = next
            }
        }
    }
}

struct Activity: View {
    enum Filter: String, CaseIterable { case all = "All", spending = "Expenses", income = "Income", pending = "Pending", transfers = "Transfers" }
    enum Period: String, CaseIterable { case all = "All dates", today = "Today", week = "Last 7 days", month = "This month", last = "Last month" }
    @EnvironmentObject private var store: BudgetifyStore
    @Binding var draft: EntryDraft?
    @State private var filter = Filter.all
    @State private var period = Period.all
    @State private var wallet: UUID?
    @State private var category: UUID?
    @State private var search = ""
    var restricted: Bool { wallet != nil || category != nil || filter != .all || period != .all }
    private func matches(_ row: BudgetTransaction) -> Bool {
        if let wallet, !store.linked(row).contains(where: { $0.walletID == wallet }) { return false }
        if let category, row.categoryID != category || row.isTransfer { return false }
        switch filter {
        case .pending: if row.status != .pending { return false }
        case .transfers: if !row.isTransfer { return false }
        case .income: if row.isTransfer || row.type != .income || row.status == .pending { return false }
        case .spending: if row.isTransfer || row.type != .expense { return false }
        case .all: break
        }
        let cal = Calendar.current
        switch period {
        case .all: break
        case .today: if !cal.isDateInToday(row.createdAt) { return false }
        case .week: if row.createdAt < (cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: .now)) ?? .now) { return false }
        case .month, .last:
            let date = cal.date(byAdding: .month, value: period == .last ? -1 : 0, to: .now) ?? .now
            if !cal.isDate(row.createdAt, equalTo: date, toGranularity: .month) { return false }
        }
        let term = search.clean
        if term.isEmpty { return true }
        let fields = [row.title, row.paymentMethod ?? "", row.notes ?? "", store.category(row.categoryID)?.name ?? "", MoneyFormatter.raw(row.amount)]
        return fields.contains { $0.localizedStandardContains(term) } ||
            store.linked(row).contains { store.wallet($0.walletID)?.name.localizedStandardContains(term) == true }
    }
    private func reset() { filter = .all; period = .all; wallet = nil; category = nil; search = "" }

    var body: some View {
        let rows = store.history.filter { matches($0) }
        let days = Dictionary(grouping: rows) { Calendar.current.startOfDay(for: $0.createdAt) }
        List {
            if restricted {
                Button("Clear Filters", systemImage: "xmark.circle", action: reset)
            }
            if rows.isEmpty {
                ContentUnavailableView {
                    Label(store.transactions.isEmpty ? "No activity yet" : "No matches", systemImage: "list.bullet.rectangle")
                } description: {
                    Text(store.transactions.isEmpty ? "Record your first expense or income." : "Try a different date or category.")
                } actions: {
                    if store.transactions.isEmpty { Button("Add Entry") { draft = EntryDraft() } }
                    else { Button("Show All", action: reset) }
                }.listRowBackground(Color.clear)
            }
            ForEach(days.keys.sorted(by: >), id: \.self) { day in
                Section(day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).year())) {
                    ForEach(days[day] ?? []) { row in RowButton(row: row, draft: $draft) }
                }
            }
        }
        .navigationTitle("Activity")
        .searchable(text: $search, prompt: "Transactions, accounts or notes")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { NavigationLink { MonthReview() } label: { Label("Monthly review", systemImage: "chart.bar") } }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Type", selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    Picker("Period", selection: $period) { ForEach(Period.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.menu)
                    Picker("Account", selection: $wallet) {
                        Text("All accounts").tag(UUID?.none)
                        ForEach(store.wallets) { Text($0.name).tag(Optional($0.id)) }
                    }.pickerStyle(.menu)
                    Picker("Category", selection: $category) {
                        Text("All categories").tag(UUID?.none)
                        ForEach(store.categories.filter { $0.type != .recurring }) { Text($0.name).tag(Optional($0.id)) }
                    }.pickerStyle(.menu)
                    if restricted { Button("Reset Filters", action: reset) }
                } label: { Label("Filters", systemImage: restricted ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease") }
            }
            ToolbarItem(placement: .topBarTrailing) { Button("Add entry", systemImage: "plus") { draft = EntryDraft() } }
        }
    }
}
