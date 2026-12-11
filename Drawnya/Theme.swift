import SwiftUI

// 中世紀的深墨棕與羊皮紙色，搭配金色邊框。
enum Theme {
    static let ink = Color(red: 0.075, green: 0.055, blue: 0.050)
    static let panel = Color(red: 0.118, green: 0.090, blue: 0.080)
    static let panelHigh = Color(red: 0.160, green: 0.125, blue: 0.108)
    static let parchment = Color(red: 0.937, green: 0.890, blue: 0.784)
    static let parchmentDim = Color(red: 0.690, green: 0.640, blue: 0.550)
    static let gold = Color(red: 0.808, green: 0.659, blue: 0.329)
    static let goldLight = Color(red: 0.941, green: 0.839, blue: 0.549)
    static let goldDark = Color(red: 0.588, green: 0.447, blue: 0.173)
    static let wine = Color(red: 0.470, green: 0.130, blue: 0.170)

    static let goldGradient = LinearGradient(
        colors: [goldLight, gold, goldDark],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .serif) }
    static func body(_ size: CGFloat = 16) -> Font { .system(size: size, weight: .regular, design: .serif) }
    static func label(_ size: CGFloat = 14) -> Font { .system(size: size, weight: .medium, design: .serif) }
}

/// 圓角金邊面板
struct GoldFrame: ViewModifier {
    var radius: CGFloat = 16
    var fill: Color = Theme.panel
    var inner: Bool = true

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.goldGradient, lineWidth: 1.5)
            )
            .overlay(
                Group {
                    if inner {
                        RoundedRectangle(cornerRadius: max(radius - 4, 3), style: .continuous)
                            .inset(by: 4)
                            .strokeBorder(Theme.gold.opacity(0.28), lineWidth: 0.6)
                    }
                }
            )
    }
}

extension View {
    func goldFrame(radius: CGFloat = 16, fill: Color = Theme.panel, inner: Bool = true) -> some View {
        modifier(GoldFrame(radius: radius, fill: fill, inner: inner))
    }
}

struct GoldButtonStyle: ButtonStyle {
    var filled: Bool = false
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(compact ? 14 : 17))
            .foregroundColor(filled ? Theme.ink : Theme.parchment)
            .padding(.horizontal, compact ? 14 : 22)
            .padding(.vertical, compact ? 8 : 13)
            .frame(maxWidth: compact ? nil : .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(filled ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.panelHigh))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(filled ? Theme.goldLight.opacity(0.6) : Theme.gold, lineWidth: 1.2)
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

/// 方形圖示按鈕
struct IconButton: View {
    let kind: DIconKind
    var active: Bool = false
    var size: CGFloat = 44
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DIcon(kind: kind, size: size * 0.5, color: active ? Theme.ink : Theme.parchment)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                        .fill(active ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.clear))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                        .strokeBorder(active ? Theme.goldLight.opacity(0.7) : Theme.gold.opacity(0.35), lineWidth: 1)
                )
                .opacity(disabled ? 0.35 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// 兩端帶菱形的分隔線
struct Ornament: View {
    var body: some View {
        HStack(spacing: 8) {
            Rectangle().fill(Theme.gold.opacity(0.5)).frame(height: 1)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Theme.gold)
                .frame(width: 8, height: 8)
                .rotationEffect(.degrees(45))
            Rectangle().fill(Theme.gold.opacity(0.5)).frame(height: 1)
        }
    }
}

/// 面板標題
struct PanelTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.title(18))
            .foregroundColor(Theme.goldLight)
    }
}

/// 金色滑桿（自繪，圓角）
struct GoldSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var format: (Double) -> String = { String(Int($0.rounded())) }
    var onEnd: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(Theme.label(14)).foregroundColor(Theme.parchment)
                Spacer()
                Text(format(value)).font(Theme.label(14)).foregroundColor(Theme.goldLight)
            }
            GeometryReader { geo in
                let w = geo.size.width
                let t = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.ink).frame(height: 8)
                    Capsule().strokeBorder(Theme.gold.opacity(0.45), lineWidth: 1).frame(height: 8)
                    Capsule().fill(Theme.goldGradient).frame(width: max(8, w * CGFloat(t)), height: 8)
                    Circle()
                        .fill(Theme.parchment)
                        .overlay(Circle().strokeBorder(Theme.gold, lineWidth: 2))
                        .frame(width: 22, height: 22)
                        .offset(x: w * CGFloat(t) - 11)
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            let p = min(max(0, Double(g.location.x / max(w, 1))), 1)
                            value = range.lowerBound + p * (range.upperBound - range.lowerBound)
                        }
                        .onEnded { _ in onEnd?() }
                )
            }
            .frame(height: 24)
        }
    }
}

struct GoldToggle: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack {
                Text(title).font(Theme.label(14)).foregroundColor(Theme.parchment)
                Spacer()
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule().fill(isOn ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.ink))
                        .frame(width: 46, height: 26)
                    Capsule().strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1).frame(width: 46, height: 26)
                    Circle().fill(Theme.parchment).frame(width: 20, height: 20).padding(.horizontal, 3)
                }
                .animation(.easeOut(duration: 0.15), value: isOn)
            }
        }
        .buttonStyle(.plain)
    }
}

/// 二選一／多選一分段控制
struct GoldSegments<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<items.count, id: \.self) { i in
                let item = items[i]
                Button { selection = item.0 } label: {
                    Text(item.1)
                        .font(Theme.label(14))
                        .foregroundColor(selection == item.0 ? Theme.ink : Theme.parchment)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(selection == item.0 ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.ink))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(Theme.gold.opacity(selection == item.0 ? 0.9 : 0.4), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
