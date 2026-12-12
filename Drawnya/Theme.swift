import SwiftUI
import UIKit

struct Palette {
    let workspace: UIColor
    let ink: UIColor
    let panel: UIColor
    let panelHigh: UIColor
    let fg: UIColor
    let fgDim: UIColor
    let silver: UIColor
    let silverLight: UIColor
    let silverDark: UIColor
}

private func g(_ v: CGFloat) -> UIColor { UIColor(white: v, alpha: 1) }

/// 黑、白、灰三種介面，強調色一律是銀色
enum Theme {
    private static let grayPalette = Palette(
        workspace: g(0.13), ink: g(0.20), panel: g(0.26), panelHigh: g(0.33),
        fg: g(0.94), fgDim: g(0.68), silver: g(0.78), silverLight: g(0.90), silverDark: g(0.58))
    private static let blackPalette = Palette(
        workspace: g(0.0), ink: g(0.03), panel: g(0.09), panelHigh: g(0.15),
        fg: g(0.94), fgDim: g(0.62), silver: g(0.76), silverLight: g(0.90), silverDark: g(0.52))
    private static let whitePalette = Palette(
        workspace: g(0.80), ink: g(0.96), panel: g(1.0), panelHigh: g(0.90),
        fg: g(0.12), fgDim: g(0.42), silver: g(0.42), silverLight: g(0.55), silverDark: g(0.28))

    static var palette: Palette {
        switch Prefs.shared.theme {
        case .gray: return grayPalette
        case .black: return blackPalette
        case .white: return whitePalette
        }
    }

    static var workspace: Color { Color(uiColor: palette.workspace) }
    static var ink: Color { Color(uiColor: palette.ink) }
    static var panel: Color { Color(uiColor: palette.panel) }
    static var panelHigh: Color { Color(uiColor: palette.panelHigh) }
    static var fg: Color { Color(uiColor: palette.fg) }
    static var fgDim: Color { Color(uiColor: palette.fgDim) }
    static var silver: Color { Color(uiColor: palette.silver) }
    static var silverLight: Color { Color(uiColor: palette.silverLight) }
    static var silverDark: Color { Color(uiColor: palette.silverDark) }

    static var silverGradient: LinearGradient {
        LinearGradient(colors: [silverLight, silver, silverDark], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    static func body(_ size: CGFloat = 16) -> Font { .system(size: size, weight: .regular) }
    static func label(_ size: CGFloat = 14) -> Font { .system(size: size, weight: .medium) }
}

/// 圓角細銀邊面板
struct SilverFrame: ViewModifier {
    var radius: CGFloat = 16
    var fill: Color = Theme.panel
    var inner: Bool = true

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.silver.opacity(0.55), lineWidth: 1)
            )
    }
}

extension View {
    func silverFrame(radius: CGFloat = 16, fill: Color = Theme.panel, inner: Bool = true) -> some View {
        modifier(SilverFrame(radius: radius, fill: fill, inner: inner))
    }
}

struct SilverButtonStyle: ButtonStyle {
    var filled: Bool = false
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(compact ? 15 : 17))
            .foregroundColor(filled ? Theme.ink : Theme.fg)
            .padding(.horizontal, compact ? 18 : 24)
            .padding(.vertical, compact ? 12 : 16)
            .frame(maxWidth: compact ? nil : .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(filled ? AnyShapeStyle(Theme.silverGradient) : AnyShapeStyle(Theme.panelHigh))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.silver.opacity(filled ? 0.8 : 0.55), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

/// 方形圖示按鈕（點擊範圍就是整個方框）
struct IconButton: View {
    let kind: DIconKind
    var active: Bool = false
    var size: CGFloat = 48
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DIcon(kind: kind, size: size * 0.5, color: active ? Theme.ink : Theme.fg)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                        .fill(active ? AnyShapeStyle(Theme.silverGradient) : AnyShapeStyle(Color.clear))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                        .strokeBorder(Theme.silver.opacity(active ? 0.8 : 0.35), lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
                .opacity(disabled ? 0.35 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// 細分隔線
struct Ornament: View {
    var body: some View {
        Rectangle().fill(Theme.silver.opacity(0.35)).frame(height: 1)
    }
}

/// 面板標題
struct PanelTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.title(18))
            .foregroundColor(Theme.silverLight)
    }
}

/// 銀色滑桿（整條都能拖，觸控高度 44）
struct SilverSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var format: (Double) -> String = { String(Int($0.rounded())) }
    var onEnd: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(Theme.label(14)).foregroundColor(Theme.fg)
                Spacer()
                Text(format(value)).font(Theme.label(14)).foregroundColor(Theme.silverLight)
            }
            GeometryReader { geo in
                let w = geo.size.width
                let t = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.ink).frame(height: 8)
                    Capsule().strokeBorder(Theme.silver.opacity(0.45), lineWidth: 1).frame(height: 8)
                    Capsule().fill(Theme.silverGradient).frame(width: max(8, w * CGFloat(t)), height: 8)
                    Circle()
                        .fill(Theme.fg)
                        .overlay(Circle().strokeBorder(Theme.silver, lineWidth: 2))
                        .frame(width: 28, height: 28)
                        .offset(x: min(max(0, w * CGFloat(t) - 14), w - 28))
                }
                .frame(height: 44)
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
            .frame(height: 44)
        }
    }
}

struct SilverToggle: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack {
                Text(title).font(Theme.label(15)).foregroundColor(Theme.fg)
                Spacer()
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule().fill(isOn ? AnyShapeStyle(Theme.silverGradient) : AnyShapeStyle(Theme.ink))
                        .frame(width: 52, height: 30)
                    Capsule().strokeBorder(Theme.silver.opacity(0.6), lineWidth: 1).frame(width: 52, height: 30)
                    Circle().fill(isOn ? Theme.ink : Theme.fg).frame(width: 22, height: 22).padding(.horizontal, 4)
                }
                .animation(.easeOut(duration: 0.15), value: isOn)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 多選一分段控制
struct SilverSegments<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<items.count, id: \.self) { i in
                let item = items[i]
                Button { selection = item.0 } label: {
                    Text(item.1)
                        .font(Theme.label(15))
                        .foregroundColor(selection == item.0 ? Theme.ink : Theme.fg)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selection == item.0 ? AnyShapeStyle(Theme.silverGradient) : AnyShapeStyle(Theme.ink))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Theme.silver.opacity(selection == item.0 ? 0.8 : 0.4), lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
