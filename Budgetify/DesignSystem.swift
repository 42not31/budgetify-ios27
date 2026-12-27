import SwiftUI

extension Color {
    init(tone: String) {
        let n = UInt64(tone.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x177ADD
        self.init(red: Double(n >> 16 & 255)/255, green: Double(n >> 8 & 255)/255, blue: Double(n & 255)/255)
    }
    static let sea = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(red: 0.28, green: 0.89, blue: 0.8, alpha: 1)
            : UIColor(red: 0, green: 0.41, blue: 0.39, alpha: 1)
    })
}

struct Amount: View {
    let value: Decimal
    var plus = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("conceal") private var hidden = false

    init(_ value: Decimal, plus: Bool = false) {
        self.value = value
        self.plus = plus
    }
    var body: some View {
        let str = hidden ? "•••••" : (plus && value > 0 ? "+" : "") + MoneyFormatter.string(value)
        Text(verbatim: str)
            .monospacedDigit()
            .contentTransition(reduced || hidden ? .identity : .numericText(value: NSDecimalNumber(decimal: value).doubleValue))
            .animation(reduced || hidden ? nil : .snappy(duration: 0.35), value: value)
            .lineLimit(1).minimumScaleFactor(0.55)
            .accessibilityLabel(hidden ? "Amount hidden" : str)
            .privacySensitive()
    }
}

struct Medallion: View {
    let icon: String
    var color: Color = .sea
    var size: CGFloat = 39
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(color.mix(with: scheme == .light ? .black : .white, by: 0.22))
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: .circle)
            .accessibilityHidden(true)
    }
}

struct MoneyLine: View {
    let title: String
    let caption: String
    let value: Decimal
    var plus = false
    var ink: Color = .primary
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
                if !caption.isEmpty { Text(caption).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Amount(value, plus: plus).font(.body.weight(.semibold)).foregroundStyle(ink).layoutPriority(1)
        }
    }
}

// Curves are drawn once per size or colour change. No idle animation loop.
struct Fold: View {
    var hue: Color = .teal
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(tone: "071936"), Color(tone: "09394C"), hue.mix(with: .black, by: 0.39)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { context, size in
                let w = size.width, h = size.height
                let colors: [Color] = [.orange, hue, .mint]
                for k in 0..<3 {
                    let offset = CGFloat(k) * 0.16
                    func trace(_ shift: CGFloat) -> Path {
                        var path = Path()
                        path.move(to: CGPoint(x: -w * 0.16, y: h * (0.74 + offset + shift)))
                        path.addCurve(to: CGPoint(x: w * 1.15, y: h * (-0.2 + offset + shift)),
                                      control1: CGPoint(x: w * 0.74, y: h * (1.10 - offset + shift)),
                                      control2: CGPoint(x: w * 0.68, y: h * (-0.06 + offset + shift)))
                        return path
                    }
                    var sheet = trace(0)
                    sheet.addLine(to: CGPoint(x: w * 1.2, y: h * 1.2))
                    sheet.addLine(to: CGPoint(x: -w * 0.2, y: h * 1.2))
                    sheet.closeSubpath()
                    let c = colors[k]
                    context.fill(sheet, with: .linearGradient(Gradient(colors: [c.opacity(0.03), c.opacity(0.84)]),
                                                            startPoint: CGPoint(x: w * 0.42, y: h * 0.76),
                                                            endPoint: CGPoint(x: w, y: 0)))
                    for line in 0..<22 {
                        let a = line == 0 ? 0.75 : 0.22 - Double(line) * 0.009
                        context.stroke(trace(CGFloat(line) * 0.016), with: .color(c.mix(with: .white, by: 0.63).opacity(a)), lineWidth: line == 0 ? 1.1 : 0.55)
                    }
                }
            }
            LinearGradient(colors: [.black.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
        }
        .accessibilityHidden(true)
    }
}

struct QuickActions: View {
    let action: (EntryMode) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 9))
        GlassEffectContainer(spacing: 8) {
            layout {
                ForEach(EntryMode.allCases) { mode in
                    Button { action(mode) } label: {
                        VStack(spacing: 5) {
                            Image(systemName: mode.icon).font(.headline.weight(.bold))
                            Text(mode.rawValue).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.76)
                        }.frame(maxWidth: .infinity, minHeight: 47)
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel(mode == .transfer ? "Transfer between accounts" : "Add \(mode.rawValue.lowercased())")
                }
            }
        }
    }
}

struct PrivacyButton: View {
    @AppStorage("conceal") private var hidden = false
    var body: some View {
        Button(hidden ? "Show amounts" : "Hide amounts", systemImage: hidden ? "eye.slash" : "eye") { hidden.toggle() }
    }
}

struct FailureAlert: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.alert("Couldn’t complete that", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(message ?? "") }
    }
}

extension View {
    func issue(_ value: Binding<String?>) -> some View { modifier(FailureAlert(message: value)) }
    func blockSurface() -> some View {
        padding(17).background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 23))
    }
}

struct FormBar: ToolbarContent {
    @Environment(\.dismiss) private var dismiss
    var ready: Bool
    var save: () -> Void
    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("Save", systemImage: "checkmark", action: save).disabled(!ready).buttonStyle(.borderedProminent) }
    }
}
