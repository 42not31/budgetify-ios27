import SwiftUI
import Charts

enum Page: String, Hashable { case wallet, activity, plans, insights }

struct ContentView: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var page: Page = .wallet
    @State private var entry: EntryDraft?
    @State private var showSettings = false
    @State private var note = ""
    @State private var firstVisit = true
    @State private var accountID: UUID?
    var body: some View {
        TabView(selection:$page) {
            Tab("Wallet", systemImage:"wallet.pass.fill",value:Page.wallet) {
                NavigationStack {
                    Home(page:$page, draft:$entry, settings:$showSettings, focus:$accountID)
                }
            }
            Tab("Activity",systemImage:"list.bullet", value:Page.activity) {
                NavigationStack { Activity(draft:$entry,wallet:accountID).id(accountID) }
            }
            Tab("Insights",systemImage:"chart.pie.fill",value:Page.insights) {
                NavigationStack { MonthReview(scope:$accountID) }
            }
            Tab("Plans",systemImage:"calendar",value:Page.plans) {
                NavigationStack { Plans() }
            }
        }
        .tint(.sea)
        .sensoryFeedback(.selection,trigger:page)
        .sensoryFeedback(.success,trigger:store.receiptID)
        .overlay(alignment:.top) {
            if store.canUndo || !note.isEmpty {
                HStack(spacing:10) {
                    if store.canUndo {
                        Button("Undo delete", systemImage:"arrow.uturn.backward") {
                            store.attempt { try store.undo() }
                        }.font(.subheadline.bold())
                        Button("Dismiss", systemImage:"xmark") { store.dismissUndo() }
                            .labelStyle(.iconOnly).frame(minWidth:42,minHeight:44)
                    } else {
                        Image(systemName:"checkmark.circle.fill").foregroundStyle(Color.earned)
                            .symbolEffect(.bounce, value:store.receiptID)
                        Text(note).font(.subheadline.bold())
                    }
                }.padding(.horizontal,20).frame(minHeight:48)
                    .background(.ultraThickMaterial,in:.capsule).shadow(color:.black.opacity(0.15), radius:12)
                    .padding(.top,8)
                    .transition(reduced ? .identity : .move(edge:.top).combined(with:.opacity))
                    .onTapGesture { note = "" }
            }
        }
        .animation(reduced ? nil : .spring(duration:0.4,bounce:0.2),value:store.canUndo)
        .task(id:store.receiptID) {
            guard !store.receipt.isEmpty else { return }
            try? await Task.sleep(for:.milliseconds(340))
            guard !Task.isCancelled else { return }
            withAnimation(reduced ? nil : .spring(duration:0.4,bounce:0.2)) { note = store.receipt }
            try? await Task.sleep(for:.milliseconds(1400))
            if !Task.isCancelled { withAnimation(reduced ? nil : .snappy) { note = "" } }
        }
        .sheet(item:$entry) { EntryEditor(initial:$0) }
        .sheet(isPresented:$showSettings) { NavigationStack { Preferences() } }
        .issue($store.failure)
        .onChange(of:phase) { _,state in if state == .active { store.reload() } }
        .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in store.reload() }
        .onChange(of:store.openEntry,initial:true) { _,requested in
            if requested { entry = EntryDraft(); store.openEntry = false }
        }
        .onAppear {
            #if targetEnvironment(simulator) && DEBUG
            if firstVisit {
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-activity") { page = .activity }
                if args.contains("-plans") { page = .plans }
                if args.contains("-review") { page = .insights }
                if args.contains("-account") { accountID = store.wallets.first?.id }
                if args.contains("-expense") { entry = EntryDraft(amount:"185",name:"Coffee",category:store.categories.first?.id) }
                if args.contains("-tour") && args.contains("-previewData") {
                    Task { @MainActor in
                        try? await Task.sleep(for:.seconds(4))
                        withAnimation(.smooth(duration:0.5)) { accountID = store.wallets.first?.id }
                        try? await Task.sleep(for:.milliseconds(1850))
                        withAnimation(.smooth(duration:0.5)) { accountID = nil }
                        try? await Task.sleep(for:.milliseconds(1600))
                        entry = EntryDraft()
                        try? await Task.sleep(for:.seconds(7))
                        page = .activity
                        try? await Task.sleep(for:.milliseconds(1400))
                        page = .insights
                        try? await Task.sleep(for:.seconds(4))
                        page = .plans
                        try? await Task.sleep(for:.seconds(3))
                        page = .wallet
                        try? await Task.sleep(for:.seconds(1))
                        let done = URL.documentsDirectory.appending(path:"tour-complete.txt")
                        try? "Completed".write(to:done,atomically:true,encoding:.utf8)
                    }
                }
                firstVisit = false
            }
            #endif
        }
        .overlay {
            if phase == .background {
                Color.paper.ignoresSafeArea().overlay { Image(systemName:"wallet.pass.fill").font(.largeTitle).foregroundStyle(Color.sea) }
            }
        }
    }
}

struct Home: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Binding var page: Page
    @Binding var draft: EntryDraft?
    @Binding var settings: Bool
    @Binding var focus: UUID?
    @State private var setup: WalletDraft?
    @State private var browse = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var size
    @AppStorage("conceal") private var hidden = false
    @AppStorage("seascape") private var seascape = false
    @Environment(\.colorScheme) private var scheme
    @Namespace private var origin
    private var selected: Wallet? { store.wallet(focus) }
    private var fresh: Bool { store.transactions.isEmpty && store.wallets.count == 1 && store.grandTotal == 0 }
    private var recent: [BudgetTransaction] {
        if let focus { return Array(store.transactions.filter { $0.walletID == focus }.prefix(5)) }
        return Array(store.history.prefix(5))
    }
    private var pageIDs: [UUID?] { [nil] + store.wallets.map { Optional($0.id) } }

    var body: some View {
        GeometryReader { g in
            let top = max(12, g.safeAreaInsets.top)
            ScrollView {
                VStack(spacing:0) {
                    let cap = scheme == .dark ? top : 11
                    header(top:cap)
                        .frame(height:cap + (size.isAccessibilitySize ? 430 : 338))
                        .clipShape(.rect(cornerRadius:scheme == .dark ? 0 : 30))
                        .padding(.horizontal,scheme == .dark ? 0 : 9)
                        .padding(.top,scheme == .dark ? 0 : top + 3)
                    VStack(alignment:.leading,spacing:20) {
                        if fresh, let first = store.wallets.first {
                            start(first).enter(1)
                        } else {
                            summaries.enter(1)
                            let pending = store.transactions.filter { $0.status == .pending && (focus == nil || $0.walletID == focus) }.total
                            if pending > 0 {
                                NavigationLink { PendingList(account:focus) } label: {
                                    HStack(spacing:12) {
                                        Image(systemName:"clock.fill").foregroundStyle(Color.spent)
                                        Text("Pending income").font(.subheadline.weight(.medium))
                                        Spacer()
                                        Amount(pending).font(.subheadline.bold())
                                        Image(systemName:"chevron.right").foregroundStyle(.secondary).font(.caption2.bold())
                                    }.frame(minHeight:44).padding(.horizontal,15).surface(16)
                                }.buttonStyle(Touch()).enter(2)
                            }
                        }
                        history.enter(3)
                    }.padding(.horizontal,20).padding(.top,20).padding(.bottom,32)
                }
            }.scrollIndicators(.hidden).ignoresSafeArea(.container,edges:.top)
        }
        .background(Color.paper.ignoresSafeArea())
        .toolbarVisibility(.hidden,for:.navigationBar)
        .navigationDestination(isPresented:$browse) {
            if reduced { Accounts() }
            else { Accounts().navigationTransition(.zoom(sourceID:"accounts",in:origin)) }
        }
        .onChange(of:store.revision) { _,_ in if store.wallet(focus) == nil { focus = nil } }
        .sheet(item:$setup) { AccountEditor(initial:$0) }
    }

    private func header(top: CGFloat) -> some View {
        let index = pageIDs.firstIndex(of:focus) ?? 0
        let stopMotion = reduced || scheme == .light
        let alt = (index % 2 == 1) != seascape
        return ZStack {
            Scenery(coast:alt,shift:Double((index/2)%5)*24,live:page == .wallet)
                // Stretch only the art. The light card has a positive resting inset.
                .visualEffect { content, geometry in
                    let y = geometry.frame(in:.scrollView).minY
                    return content.scaleEffect(stopMotion ? 1 : 1 + max(y,0) / max(1,geometry.size.height),anchor:.bottom)
                }
                .id(index).transition(.opacity)
                .animation(reduced ? nil : .easeInOut(duration:0.46), value:index)
            LinearGradient(stops:[.init(color:.clear,location:0.65),.init(color:Color(tone:"050B26").opacity(0.7),location:1)], startPoint:.top,endPoint:.bottom)
            TabView(selection:$focus) {
                ForEach(pageIDs,id:\.self) { key in
                    let item = store.wallet(key)
                    VStack(spacing:4) {
                        Amount(item.map { store.balance(for:$0) } ?? store.grandTotal)
                            .font(.system(size:size.isAccessibilitySize ? 58 : 49,weight:.semibold, design:.rounded))
                            .tracking(-1.6)
                            .shadow(color:.black.opacity(0.12),radius:4)
                            .padding(.horizontal,24)
                        if pageIDs.count <= 9 {
                            HStack(spacing:5) {
                                ForEach(pageIDs,id:\.self) { dot in
                                    Capsule().fill(.white.opacity(dot == key ? 0.95 : 0.38))
                                        .frame(width:dot == key ? 15 : 5,height:5)
                                }
                            }.accessibilityHidden(true).padding(.top,4)
                        } else {
                            Text("\(index+1) of \(pageIDs.count)").font(.caption)
                        }
                        Spacer(minLength:0)
                    }.frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
                        .tag(key).accessibilityHint("Swipe to change accounts")
                }
            }.tabViewStyle(.page(indexDisplayMode:.never))
                .padding(.top,top + 56).padding(.bottom,101)
            VStack(spacing:0) {
                HStack {
                    PrivacyButton().buttonStyle(.glass).buttonBorderShape(.circle)
                    Spacer()
                    Menu {
                        Button("Total balance",systemImage:"wallet.pass") { focus = nil }
                        ForEach(store.wallets) { item in
                            Button(item.name,systemImage:item.symbol) { focus = item.id }
                        }
                        Divider()
                        Button("Manage Accounts",systemImage:"slider.horizontal.3") { browse = true }
                    } label: {
                        HStack(spacing:6) {
                            Text(selected?.name ?? "Total balance").font(.headline).lineLimit(1).minimumScaleFactor(0.68)
                            Image(systemName:"chevron.down").font(.caption.bold())
                        }.frame(minHeight:44)
                    }.tint(.white)
                    Spacer()
                    Button { settings = true } label: {
                        Image(systemName:"gearshape").frame(width:27,height:32)
                    }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Settings")
                }.dynamicTypeSize(...DynamicTypeSize.xxxLarge).padding(.horizontal,20).padding(.top,top+3)
                Spacer()
                HStack(spacing:0) {
                    ForEach(EntryMode.allCases) { mode in
                        heroAction(mode == .expense ? "Spend" : mode.rawValue,mode.icon) {
                            draft = EntryDraft(mode:mode,wallet:focus)
                        }
                    }
                    heroAction("Accounts","rectangle.stack") { browse = true }
                        .matchedTransitionSource(id:"accounts",in:origin)
                }.dynamicTypeSize(...DynamicTypeSize.xxLarge).padding(.horizontal,12).padding(.bottom,19)
            }
        }
        .foregroundStyle(.white).environment(\.colorScheme,.dark)
        .clipShape(.rect(bottomLeadingRadius:34,bottomTrailingRadius:34))
        .animation(reduced ? nil : .smooth(duration:0.4),value:focus)
        .sensoryFeedback(.selection,trigger:focus)
    }

    private func heroAction(_ name: String, _ icon: String, action:@escaping ()->Void) -> some View {
        VStack(spacing:6) {
            Button(action:action) {
                Image(systemName:icon).font(.system(size:21,weight:.semibold)).frame(width:35,height:37)
            }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(name)
            Text(name).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.72)
                .shadow(color:.black,radius:5).accessibilityHidden(true).onTapGesture(perform:action)
        }.frame(maxWidth:.infinity)
    }

    private func start(_ wallet:Wallet) -> some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Make it yours").font(.title2.bold())
            Button { setup = WalletDraft(wallet) } label: {
                HStack(spacing:14) {
                    Medallion(icon:"building.columns.fill",color:.sea,size:48)
                    VStack(alignment:.leading,spacing:4) {
                        Text("Set opening balance").font(.headline)
                        Text("Start with your bank or cash.").font(.subheadline).foregroundStyle(.secondary)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    Image(systemName:"arrow.right.circle.fill").font(.title).foregroundStyle(Color.sea)
                }.blockSurface()
            }.buttonStyle(Touch())
            Button { settings = true } label: {
                Label("Restore a backup",systemImage:"arrow.down.doc").font(.subheadline.bold()).frame(maxWidth:.infinity,minHeight:44)
            }
        }
    }

    private var summaries: some View {
        let rows = store.month(.now).filter { focus == nil || $0.walletID == focus }
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing:12)) : AnyLayout(HStackLayout(spacing:12))
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(Date.now.formatted(.dateTime.month(.wide))).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                Button { page = .insights } label: {
                    if size.isAccessibilitySize {
                        Image(systemName:"chart.pie.fill").frame(minWidth:44,minHeight:44)
                    } else {
                        Label("Insights",systemImage:"chart.pie.fill").font(.subheadline.weight(.semibold))
                    }
                }.accessibilityLabel("Insights")
            }
            layout {
                ForEach(TransactionType.allCases, id:\.self) { type in
                    let subset = rows.filter { $0.type == type }
                    let income = type == .income
                    let color:Color = income ? .earned : .spent
                    Button { page = .insights } label: {
                        VStack(alignment:.leading,spacing:6) {
                            Label(income ? "Income" : "Spent",systemImage:income ? "arrow.down.left" : "arrow.up.right")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(color)
                            Amount(subset.total).font(.system(.title2,design:.rounded,weight:.bold))
                            if !hidden {
                                MiniBars(rows:subset,color:color).frame(height:27).padding(.top,3)
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(15)
                            .background(LinearGradient(colors:[color.opacity(0.13),color.opacity(0.035)],startPoint:.topLeading,endPoint:.bottomTrailing),in:.rect(cornerRadius:22))
                            .surface(22)
                    }.buttonStyle(Touch(scale:0.93))
                }
            }
        }
    }

    private var history: some View {
        VStack(spacing:10) {
            HStack {
                Text("Recent activity").font(.title3.bold())
                Spacer()
                if !recent.isEmpty {
                    Button { page = .activity } label: {
                        if size.isAccessibilitySize {
                            Image(systemName:"chevron.forward.circle.fill").frame(minWidth:44,minHeight:44)
                        } else {
                            Text("See all").font(.subheadline.weight(.semibold))
                        }
                    }.accessibilityLabel("See all activity")
                }
            }
            if recent.isEmpty {
                Button { draft = EntryDraft(wallet:focus) } label: {
                    HStack(spacing:13) {
                        Medallion(icon:"plus",color:.glow)
                        Text("Log your first expense").font(.headline)
                        Spacer()
                        Image(systemName:"chevron.right").font(.caption.bold())
                    }.blockSurface()
                }.buttonStyle(Touch())
            } else {
                ForEach(recent) { row in
                    RowButton(row:row,draft:$draft)
                        .transition(.move(edge:.top).combined(with:.opacity))
                    if row.id != recent.last?.id { Divider().padding(.leading,58) }
                }
            }
        }.animation(reduced ? nil : .snappy(duration:0.3),value:recent.map(\.id))
    }
}

struct MiniBars: View {
    let rows:[BudgetTransaction]
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var raised = false
    var body: some View {
        let bins = Dictionary(grouping:rows) { (Calendar.current.component(.day,from:$0.createdAt)-1)/2 }.mapValues(\.total)
        let high = max(0.01, NSDecimalNumber(decimal:bins.values.max() ?? 0).doubleValue)
        HStack(alignment:.bottom, spacing:3) {
            ForEach(0..<16,id:\.self) { i in
                let v = NSDecimalNumber(decimal:bins[i] ?? 0).doubleValue / high
                Capsule().fill(v > 0 ? color : color.opacity(0.25))
                    .frame(maxWidth:.infinity)
                    .frame(height:raised || reduced ? (v > 0 ? max(5,v*27) : 3) : 3)
                    .animation(reduced ? nil : .spring(duration:0.44,bounce:0.22).delay(Double(i)*0.016),value:raised)
            }
        }.frame(maxHeight:.infinity,alignment:.bottom).onAppear { raised = true }.accessibilityHidden(true)
    }
}


struct Slice: Identifiable {
    let id: UUID
    let name: String
    let symbol: String
    let color: Color
    let total: Decimal
    var number: Double { NSDecimalNumber(decimal:total).doubleValue }
}

struct MonthReview: View {
    @EnvironmentObject private var store: BudgetifyStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("conceal") private var hidden = false
    @Binding var scope:UUID?
    @State private var offset = 0
    @State private var index = 0
    @State private var angle:Double?
    @State private var day:Int?
    @State private var animated = false
    private var month:Date { Calendar.current.date(byAdding:.month,value:offset,to:.now) ?? .now }
    private var items:[BudgetTransaction] { store.month(month).filter { scope == nil || $0.walletID == scope } }
    private var costs:[BudgetTransaction] { items.filter { $0.type == .expense } }
    private var slices:[Slice] {
        let map = Dictionary(grouping:costs,by:\.categoryID)
        return map.map { key,rows in
            let cat = store.category(key)
            return Slice(id:key,name:cat?.name ?? "Other",symbol:cat?.symbol ?? "tag.fill",color:.token(cat),total:rows.total)
        }.sorted { $0.total == $1.total ? $0.name < $1.name : $0.total > $1.total }
    }
    private func pick(_ data:[Slice]) -> Slice? {
        guard let angle else { return nil }
        var sum = 0.0
        for slice in data {
            sum += slice.number
            if angle <= sum { return slice }
        }
        return nil
    }

    var body: some View {
        let data = slices
        let selected = pick(data)
        ScrollView {
            VStack(spacing:18) {
                HStack {
                    Button { move(-1) } label: { Image(systemName:"chevron.left").frame(width:31,height:33) }
                        .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Previous month")
                    Spacer()
                    Button { move(-offset) } label: {
                        VStack(spacing:2) {
                            Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                            Text(store.wallet(scope)?.name ?? "All accounts").font(.caption).foregroundStyle(.secondary)
                        }.contentTransition(.numericText(value:Double(offset)))
                    }.buttonStyle(Touch()).accessibilityHint("Return to this month")
                    Spacer()
                    Button { move(1) } label: { Image(systemName:"chevron.right").frame(width:31,height:33) }
                        .buttonStyle(.glass).buttonBorderShape(.circle).disabled(offset == 0).accessibilityLabel("Next month")
                }
                SwitchRail(titles:["Categories","Daily"], index:$index)
                if hidden {
                    ContentUnavailableView("Amounts hidden",systemImage:"eye.slash",description:Text("Tap the eye to reveal your spending."))
                } else if data.isEmpty {
                    VStack(spacing:10) {
                        Image(systemName:"chart.pie").font(.system(size:49,weight:.light)).foregroundStyle(Color.sea)
                        Text("No spending this month").font(.headline)
                        Text("Your first expense will appear here.").font(.subheadline).foregroundStyle(.secondary)
                    }.padding(.vertical,36).enter()
                } else if index == 0 {
                    ring(data,selected).transition(reduced ? .identity : .scale(scale:0.87).combined(with:.opacity))
                } else {
                    daily.transition(reduced ? .identity : .opacity.combined(with:.offset(y:14)))
                }
                HStack(spacing:14) {
                    stat("Income",items.filter { $0.type == .income }.total,.earned)
                    Divider().frame(height:32)
                    stat("Spent",costs.total,.spent)
                    Divider().frame(height:32)
                    stat("Net",items.filter { $0.type == .income }.total - costs.total,.sea)
                }.padding(.vertical,15).padding(.horizontal,10).surface(21)
                if !data.isEmpty {
                    VStack(alignment:.leading,spacing:15) {
                        Text("By category").font(.title3.bold())
                        ForEach(data) { item in
                            NavigationLink {
                                CategoryDetail(category:item.id,month:month,account:scope)
                            } label: {
                                HStack(spacing:12) {
                                    Medallion(icon:item.symbol,color:item.color)
                                    VStack(spacing:8) {
                                        HStack {
                                            Text(item.name).font(.subheadline.bold()).lineLimit(2)
                                            Spacer()
                                            Amount(item.total).font(.system(.subheadline,design:.rounded,weight:.bold))
                                        }
                                        if !hidden {
                                            GeometryReader { g in
                                                Capsule().fill(item.color.opacity(0.13)).overlay(alignment:.leading) {
                                                    Capsule().fill(item.color.gradient)
                                                        .frame(width:g.size.width * CGFloat(item.number/max(0.01, NSDecimalNumber(decimal:costs.total).doubleValue)))
                                                }
                                            }.frame(height:5)
                                        }
                                    }
                                    Image(systemName:"chevron.right").font(.caption2.bold()).foregroundStyle(.secondary)
                                }.frame(minHeight:48).contentShape(Rectangle())
                            }.buttonStyle(Touch()).opacity(selected == nil || selected?.id == item.id ? 1 : 0.55)
                        }
                    }
                }
                Text("Totals exclude transfers and pending income.").font(.footnote).foregroundStyle(.secondary)
            }.padding(.horizontal,20).padding(.bottom,30)
        }
        .backdrop().navigationTitle("Insights").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement:.topBarLeading) {
                Menu {
                    Button("All accounts") { scope = nil }
                    ForEach(store.wallets) { wallet in Button(wallet.name) { scope = wallet.id } }
                } label: { Label("Choose account",systemImage:"rectangle.stack") }
            }
            ToolbarItem(placement:.topBarTrailing) { PrivacyButton() }
        }
        .onChange(of:scope) { _,_ in reset() }
        .onChange(of:index) { _,_ in reset() }
        #if targetEnvironment(simulator) && DEBUG
        .task {
            if ProcessInfo.processInfo.arguments.contains("-tour") {
                try? await Task.sleep(for:.milliseconds(1200))
                angle = 1
                try? await Task.sleep(for:.milliseconds(1200))
                withAnimation(.snappy) { index = 1 }
            }
        }
        #endif
        .sensoryFeedback(.selection,trigger:selected?.id)
        .sensoryFeedback(.selection,trigger:day)
    }

    private func stat(_ name:String, _ value:Decimal, _ ink:Color) -> some View {
        VStack(spacing:5) {
            Text(name).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Amount(value).font(.system(.subheadline,design:.rounded,weight:.bold)).foregroundStyle(ink)
        }.frame(maxWidth:.infinity)
    }
    private func reset() { angle = nil; day = nil }
    private func move(_ by:Int) {
        withAnimation(reduced ? nil : .smooth(duration:0.32)) { offset += by; reset() }
    }
    private func ring(_ data:[Slice], _ selected:Slice?) -> some View {
        Chart(data) { item in
            SectorMark(angle:.value("Spent",item.number),innerRadius:.ratio(0.76),
                       outerRadius:.ratio(selected?.id == item.id ? 1.0 : 0.94),angularInset:data.count > 1 ? 1.8 : 0)
                .cornerRadius(7)
                .foregroundStyle(item.color.gradient)
                .opacity(selected == nil || selected?.id == item.id ? 1 : 0.35)
                .accessibilityLabel(item.name).accessibilityValue(MoneyFormatter.string(item.total))
        }.chartLegend(.hidden)
            .chartAngleSelection(value:$angle)
            .frame(width:248,height:248)
            .rotationEffect(.degrees(animated || reduced ? 0 : -55))
            .scaleEffect(animated || reduced ? 1 : 0.94)
            .animation(reduced ? nil : .spring(duration:0.34,bounce:0.18),value:selected?.id)
            .animation(reduced ? nil : .spring(duration:0.63,bounce:0.16),value:animated)
            .overlay {
                VStack(spacing:5) {
                    Text(selected?.name ?? "Total spent").font(.subheadline.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                    Amount(selected?.total ?? costs.total).font(.system(size:25,weight:.bold,design:.rounded))
                    if let selected {
                        Text((selected.total/costs.total).formatted(.percent.precision(.fractionLength(0)))).font(.subheadline.bold()).foregroundStyle(selected.color)
                    } else {
                        Text("\(costs.count) entries").font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(width:142).allowsHitTesting(false)
            }
            .onAppear { animated = true }
    }
    private var daily: some View {
        let cal = Calendar.current
        let span = cal.range(of:.day,in:.month,for:month)?.count ?? 31
        let sums = Dictionary(grouping:costs) { cal.component(.day,from:$0.createdAt) }.mapValues(\.total)
        return VStack(spacing:14) {
            if let day {
                HStack { Text("Day \(day)"); Amount(sums[day] ?? 0) }.font(.headline)
            } else { Text("Drag across the days").font(.subheadline).foregroundStyle(.secondary) }
            Chart(Array(1...span),id:\.self) { i in
                BarMark(x:.value("Day",i), y:.value("Spent",NSDecimalNumber(decimal:sums[i] ?? 0).doubleValue), width:.fixed(7))
                    .cornerRadius(4)
                    .foregroundStyle(day == i ? Color.spent : Color.sea)
                    .opacity(day == nil || day == i ? 1 : 0.42)
            }
            .chartXScale(domain:0...(span+1))
            .chartXAxis { AxisMarks(values:[1,7,14,21,span]) }
            .chartYAxis(.hidden)
            .chartXSelection(value:$day)
            .frame(height:175)
        }.frame(height:240)
    }
}

struct CategoryDetail: View {
    @EnvironmentObject private var store: BudgetifyStore
    let category: UUID
    let month: Date
    let account:UUID?
    @State private var draft: EntryDraft?
    var body: some View {
        List(store.month(month).filter { $0.categoryID == category && $0.type == .expense && (account == nil || $0.walletID == account) }) { row in
            RowButton(row: row, draft: $draft)
        }.backdrop().navigationTitle(store.category(category)?.name ?? "Expenses")
            .sheet(item: $draft) { EntryEditor(initial: $0) }
    }
}

struct PendingList: View {
    let account:UUID?
    @EnvironmentObject private var store: BudgetifyStore
    @State private var draft: EntryDraft?
    var body: some View {
        let waiting = store.transactions.filter { $0.status == .pending && (account == nil || $0.walletID == account) }
        List(waiting) { row in
            RowButton(row: row, draft: $draft)
        }.backdrop().navigationTitle("Pending income")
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
                          color: transfer ? .blue : pending ? .spent : Color.token(cat))
                MoneyLine(title: transfer ? "Transfer" : row.title, caption: (pending ? "Pending · " : "") + caption,
                          value: transfer || incoming ? row.amount : -row.amount, plus: incoming && !transfer && !pending,
                          ink: pending || transfer ? .secondary : incoming ? .earned : .primary)
            }.frame(minHeight: 46).contentShape(Rectangle())
        }
        .padding(.vertical,4).buttonStyle(Touch())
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
    init(draft:Binding<EntryDraft?>,wallet:UUID?) { _draft = draft; _wallet = State(initialValue:wallet) }
    @Environment(\.accessibilityReduceMotion) private var reduced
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
        let stopMotion = reduced
        let rows = store.history.filter { matches($0) }
        let days = Dictionary(grouping: rows) { Calendar.current.startOfDay(for: $0.createdAt) }
        List {
            VStack(alignment:.leading, spacing:14) {
                ScrollView(.horizontal) {
                    HStack(spacing:8) {
                        ForEach(Filter.allCases,id:\.self) { choice in
                            Button {
                                withAnimation(reduced ? nil : .snappy) { filter = choice }
                            } label: {
                                Text(choice.rawValue).font(.subheadline.weight(.semibold))
                                    .padding(.horizontal,16).frame(minHeight:43)
                                    .foregroundStyle(filter == choice ? Color.paper : Color.primary)
                                    .background(filter == choice ? Color.sea : Color.panel,in:.capsule)
                            }.buttonStyle(Touch()).accessibilityAddTraits(filter == choice ? .isSelected : [])
                        }
                    }
                }.scrollIndicators(.hidden)
                if restricted {
                    Button(action:reset) {
                        Label([store.wallet(wallet)?.name,store.category(category)?.name,period != .all ? period.rawValue : nil,"Clear filters"].compactMap { $0 }.joined(separator:" · "),systemImage:"xmark.circle.fill").font(.subheadline)
                    }
                }
            }.listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.clear)
                .sensoryFeedback(.selection,trigger:filter).enter()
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
                Section(Calendar.current.isDateInToday(day) ? "Today" : Calendar.current.isDateInYesterday(day) ? "Yesterday" : day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year())) {
                    ForEach(days[day] ?? []) { row in
                        RowButton(row:row,draft:$draft).listRowBackground(Color.panel)
                            .scrollTransition { view,phase in
                                view.scaleEffect(stopMotion || phase.isIdentity ? 1 : 0.97)
                            }
                    }
                }
            }
        }
        .backdrop().navigationTitle("Activity")
        .searchable(text: $search, placement:.navigationBarDrawer(displayMode:.always), prompt: "Transactions, accounts or notes")
        .toolbar {
            ToolbarItem(placement:.topBarLeading) { PrivacyButton() }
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
