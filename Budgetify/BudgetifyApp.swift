import SwiftUI
import SwiftData

@main
struct BudgetifyApp: App {
    @State private var store: BudgetifyStore?
    @State private var failed = false
    @AppStorage("theme") private var theme = "System"

    var body: some Scene {
        WindowGroup {
            Group {
                if let store {
                    #if targetEnvironment(simulator) && DEBUG
                    if ProcessInfo.processInfo.arguments.contains("-review") {
                        NavigationStack { MonthReview() }.environmentObject(store)
                    } else {
                        ContentView().environmentObject(store)
                    }
                    #else
                    ContentView().environmentObject(store)
                    #endif
                } else if failed {
                    ContentUnavailableView {
                        Label("Couldn’t open your wallet", systemImage: "lock.fill")
                    } description: {
                        Text("Unlock your iPhone and try again. Your saved data hasn’t been reset.")
                    } actions: {
                        Button("Try Again") { load(retry: true) }.buttonStyle(.glassProminent)
                    }
                } else {
                    ProgressView().task { load(retry: false) }
                }
            }
            .preferredColorScheme(theme == "Dark" ? .dark : theme == "Light" ? .light : nil)
        }
    }

    private func load(retry: Bool) {
        do {
            #if targetEnvironment(simulator) && DEBUG
            if ProcessInfo.processInfo.arguments.contains("-previewData") {
                let sample = try BudgetifyPersistence.open(memory: true)
                try sample.populateSample()
                store = sample
                return
            }
            #endif
            if retry { BudgetifyPersistence.shared = Result { try BudgetifyPersistence.open() } }
            store = try BudgetifyPersistence.shared.get()
        } catch { failed = true }
    }
}

#if targetEnvironment(simulator) && DEBUG
extension BudgetifyStore {
    func populateSample() throws {
        let bank = wallets[0].id
        try saveWallet(id: bank, name: "Everyday", opening: 7400, kind: .bank, group: groups[0].id, color: "147FFF")
        try saveWallet(id: nil, name: "Cash", opening: 600, kind: .cash, group: groups[0].id, color: "269C63")
        let entries = [("Salary", "Studio", "42000"), ("Transport","Metro","80"), ("Shopping","Bookshop","1299"),
                       ("Food","Lunch","340"), ("Health","Pharmacy","643.50"), ("Food","Coffee","185")]
        for (index, entry) in entries.enumerated() {
            let date = Calendar.current.date(byAdding: .day, value: index - 5, to: .now)!
            try save(EntryDraft(mode: index == 0 ? .income : .expense, amount: entry.2, name: entry.1,
                                wallet: bank, category: categories.first { $0.name == entry.0 }?.id, date: date))
        }
        try save(EntryDraft(mode: .income, amount: "6000", name: "Invoice", wallet: bank, pending: true))
        for (i, name) in ["Music", "Phone", "Cloud storage"].enumerated() {
            try savePlan(PlanDraft(style: i == 1 ? .emi : .subscription, name: name, amount: ["129","2100","75"][i],
                                   wallet: bank, category: categories.first { $0.type == .recurring }?.id, day: [2,13,26][i]))
        }
    }
}
#endif
