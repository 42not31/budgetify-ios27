import SwiftUI

extension Color {
    init(tone: String) {
        let n = UInt64(tone.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x526EFF
        self.init(red: Double(n >> 16 & 255)/255, green: Double(n >> 8 & 255)/255, blue: Double(n & 255)/255)
    }
    static func adaptive(_ day: String, _ night: String) -> Color {
        let light = UIColor(Color(tone: day)), dark = UIColor(Color(tone: night))
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    static let paper = adaptive("F5F6FC","090D1B")
    static let panel = adaptive("FFFFFF","151B2D")
    static let sea = adaptive("5140CE","B7A9FF")
    static let earned = adaptive("007C60","6CE6BD")
    static let spent = adaptive("BB4930","FFA782")
    static let glow = adaptive("336CDB","80B8FF")
    static func token(_ category: BudgetCategory?) -> Color {
        guard let c = category else { return .sea }
        switch c.colorHex.uppercased() {
        case "6D28D9": return .spent
        case "8B5CF6": return .sea
        case "00D2C8": return .glow
        case "A78BFA": return .adaptive("AD6800","FFCE7B")
        case "EF5350": return .adaptive("BF3168","FF90BC")
        case "DE6192": return .adaptive("8038C6","DB9DFF")
        case "10D98A","089481": return .earned
        default: return Color(tone:c.colorHex)
        }
    }
}

struct Touch: ButtonStyle {
    var scale: CGFloat = 0.955
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? scale : 1)
            .opacity(configuration.isPressed ? 0.74 : 1)
            .animation(reduced ? nil : .spring(duration: 0.24, bounce: 0.31), value: configuration.isPressed)
    }
}

struct Arrival: ViewModifier {
    let step: Int
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var landed = false
    func body(content: Content) -> some View {
        content
            .opacity(landed || reduced ? 1 : 0.74)
            .offset(y: landed || reduced ? 0 : 15)
            .onAppear {
                withAnimation(reduced ? nil : .spring(duration: 0.46, bounce: 0.14).delay(Double(min(5,step)) * 0.045)) {
                    landed = true
                }
            }
    }
}

extension View {
    func enter(_ step: Int = 0) -> some View { modifier(Arrival(step: step)) }
    func surface(_ radius: CGFloat = 24, fill: Color = .panel) -> some View {
        background(fill, in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(.primary.opacity(0.045)) }
    }
    func blockSurface() -> some View { padding(17).surface() }
    func issue(_ value: Binding<String?>) -> some View { modifier(FailureAlert(message: value)) }
    func backdrop() -> some View { scrollContentBackground(.hidden).background(Color.paper.ignoresSafeArea()) }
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
            .lineLimit(1).minimumScaleFactor(0.48)
            .accessibilityLabel(hidden ? "Amount hidden" : str)
            .privacySensitive()
    }
}

struct Medallion: View {
    let icon: String
    var color: Color = .sea
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.15).gradient, in: .rect(cornerRadius: size * 0.38))
            .overlay { RoundedRectangle(cornerRadius:size * 0.38).strokeBorder(color.opacity(0.12)) }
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
                Text(title).font(.body.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
                if !caption.isEmpty { Text(caption).font(.footnote).foregroundStyle(.secondary).lineLimit(3) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Amount(value, plus: plus).font(.system(.body, design:.rounded, weight:.semibold)).foregroundStyle(ink).layoutPriority(1)
        }
    }
}

struct Scenery: View {
    let coast: Bool
    var shift: Double = 0
    var live = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @AppStorage("stillSky") private var still = false
    @State private var shimmer = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Image(coast ? "Coast" : "Summit").resizable().accessibilityHidden(true)
                    .frame(width:w, height:h).hueRotation(.degrees(shift))
                if live && !reduced && !still && phase == .active {
                    Group {
                        ForEach(0..<13, id:\.self) { i in
                            Circle().fill(Color.white)
                                .frame(width:i % 3 == 0 ? 2.1 : 1.3)
                                .opacity(shimmer ? 0.16 : 0.86)
                                .position(x:w * CGFloat((i*37+7)%99)/100, y:h * CGFloat((i*17+3)%40)/100)
                                .animation(.easeInOut(duration:1.5 + Double(i%4)*0.4).repeatForever().delay(Double(i)*0.17), value:shimmer)
                        }
                        ForEach(0..<6, id:\.self) { i in
                            Capsule().fill(Color.white.opacity(shimmer ? 0.05 : 0.46))
                                .frame(width: CGFloat(6 + (i*17)%26), height: 1)
                                .scaleEffect(x:shimmer ? 1.35 : 0.6, y:1)
                                .position(x:w * ((coast ? 0.28 : 0.73) + CGFloat(i%3-1)*0.025), y:h * (0.725 + CGFloat(i)*0.018))
                                .animation(.easeInOut(duration:1.1 + Double(i%3)*0.5).repeatForever().delay(Double(i)*0.22), value:shimmer)
                        }
                    }.onAppear { shimmer = true }.onDisappear { shimmer = false }
                }
            }
            .frame(width:w,height:h).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct PrivacyButton: View {
    @AppStorage("conceal") private var hidden = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        Button { withAnimation(reduced ? nil : .smooth(duration:0.22)) { hidden.toggle() } } label: {
            Image(systemName:hidden ? "eye.slash" : "eye").contentTransition(.symbolEffect(.replace))
                .frame(width:27,height:32)
        }.accessibilityLabel(hidden ? "Show amounts" : "Hide amounts")
            .sensoryFeedback(.selection,trigger:hidden)
    }
}

struct FailureAlert: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.alert("Couldn’t complete that", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { dismissMessage() }
        } message: { Text(message ?? "") }
    }
    func dismissMessage() { message = nil }
}

struct FormBar: ToolbarContent {
    @Environment(\.dismiss) private var dismiss
    var ready: Bool
    var save: () -> Void
    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("Save", systemImage: "checkmark", action: save).disabled(!ready).buttonStyle(.glassProminent) }
    }
}

struct SwitchRail: View {
    let titles: [String]
    @Binding var index: Int
    var color: Color = .sea
    @Namespace private var rail
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        HStack(spacing:3) {
            ForEach(titles.indices, id:\.self) { i in
                Button {
                    withAnimation(reduced ? nil : .spring(duration:0.32,bounce:0.18)) { index = i }
                } label: {
                    Text(titles[i]).font(.subheadline.weight(.semibold))
                        .foregroundStyle(index == i ? color : Color.secondary)
                        .lineLimit(1).minimumScaleFactor(0.68).frame(maxWidth:.infinity,minHeight:39)
                        .background {
                            if index == i {
                                Capsule().fill(color.opacity(0.17)).matchedGeometryEffect(id:"selection",in:rail)
                            }
                        }.contentShape(Rectangle())
                }.buttonStyle(Touch()).accessibilityAddTraits(index == i ? .isSelected : [])
            }
        }.padding(4).background(.primary.opacity(0.046),in:.capsule)
            .sensoryFeedback(.selection,trigger:index)
    }
}
