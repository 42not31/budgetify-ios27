import Foundation
import SwiftData

@main
struct LedgerTests {
    static func rejects(_ body: () throws -> Void) {
        do { try body(); fatalError("Invalid operation succeeded") }
        catch { print("Expected refusal:", error.localizedDescription) }
    }

    @MainActor static func main() throws {
        let s = try BudgetifyPersistence.open(memory: true)
        let bank = s.wallets[0].id
        let family = s.groups[0].id
        precondition(s.transactions.isEmpty && s.grandTotal == 0)
        let parsed = try MoneyFormatter.parse("₹1,23,456.08")
        precondition(parsed == Decimal(string: "123456.08")!)
        precondition(MoneyFormatter.string(Decimal(string: "643.5")!) == "₹643.50")
        precondition(MoneyFormatter.string(-185) == "−₹185")
        for invalid in ["1.002","1,2","0","-20","900x","12.3.45"] { rejects { _ = try MoneyFormatter.parse(invalid) } }
        try s.saveLabel(id: family, name: "Custom", type: nil, symbol: "folder", color: "00AA88")
        try s.saveWallet(id: nil, name: "Card", opening: 100, kind: .card, group: family, color: "2277FF")
        let card = s.wallets.first { $0.kind == .card }!.id
        try s.save(EntryDraft(mode: .income, amount: "1000", wallet: bank))
        try s.save(EntryDraft(mode: .expense, amount: "110.25", wallet: bank))
        try s.save(EntryDraft(mode: .income, amount: "500", wallet: bank, pending: true))
        let settled = Decimal(string: "989.75")!
        precondition(s.grandTotal == settled && s.pendingIncome == 500 && s.monthIncome == 1000)
        try s.save(EntryDraft(mode: .transfer, amount: "500", wallet: bank, destination: card))
        precondition(s.grandTotal == settled && s.history.count == 4 && s.transactions.count == 5)
        precondition(s.monthIncome == 1000 && s.monthExpense == Decimal(string: "110.25")! && s.todayExpense == s.monthExpense)
        var move = s.draft(s.history.first { $0.isTransfer }!)
        move.amount = "820"
        try s.save(move)
        precondition(s.balance(for: s.wallet(card)!) == 920)
        move.amount = "900"
        rejects { try s.save(move) }
        move.destination = bank
        rejects { try s.save(move) }
        try s.remove(s.history.first { $0.isTransfer }!)
        precondition(s.transactions.count == 3 && s.grandTotal == settled && s.canUndo)
        try s.undo()
        precondition(s.transactions.count == 5 && s.balance(for: s.wallet(card)!) == 920)
        try s.receive(s.transactions.first { $0.status == .pending }!)
        precondition(s.pendingIncome == 0 && s.grandTotal == settled + 500)
        let cat = s.categories.first { $0.type == .recurring }!.id
        try s.savePlan(PlanDraft(name: "Stream", amount: "99", wallet: bank, category: cat, day: 31))
        try s.savePlan(PlanDraft(style: .fixed, name: "Hosting", amount: "1200", wallet: card, category: cat, frequency: .annually))
        precondition(s.commitments == 199 && s.forecast == s.grandTotal - 199)
        let cal = Calendar(identifier: .gregorian)
        let feb = cal.date(from: DateComponents(year: 2028, month: 2, day: 1))!
        let due = s.recurringPayments[0].nextDue(from: feb, calendar: cal)
        precondition(cal.component(.day, from: due) == 29)
        rejects { try s.removeWallet(card) }
        rejects { try s.removeLabel(cat) }
        let loaded = try BudgetExport.decoded(s.snapshot.encoded())
        let dest = try BudgetifyPersistence.open(memory: true)
        try dest.restore(loaded, replace: true)
        try dest.restore(loaded, replace: false)
        precondition(dest.transactions.count == 5 && dest.wallets.count == 2 && dest.grandTotal == s.grandTotal && dest.commitments == s.commitments)
        var broken = loaded
        broken.transactions.remove(at: broken.transactions.firstIndex { $0.transferID != nil }!)
        rejects { try dest.restore(broken, replace: true) }
        precondition(dest.grandTotal == s.grandTotal && dest.transactions.count == 5)
        var newer = loaded
        newer.wallets[0].initialBalance += 10
        try dest.restore(newer, replace: true)
        precondition(dest.grandTotal == s.grandTotal + 10 && dest.transactions.count == 5)
        print("Ledger checks passed · arithmetic, identities, transfers, dates, plans, persistence and backup validation")
    }
}
