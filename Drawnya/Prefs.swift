import SwiftUI
import UIKit

enum ThemeMode: String, CaseIterable {
    case gray, black, white
    var title: String {
        switch self {
        case .gray: return "灰"
        case .black: return "黑"
        case .white: return "白"
        }
    }
}

enum BGPattern: String, CaseIterable {
    case blank, dots, grid, lines, cross, waves, image
    var title: String {
        switch self {
        case .blank: return "無"
        case .dots: return "圓點"
        case .grid: return "方格"
        case .lines: return "斜線"
        case .cross: return "十字"
        case .waves: return "波浪"
        case .image: return "自訂圖片"
        }
    }
}

/// 使用者偏好（外觀與手勢），存在 UserDefaults
final class Prefs: ObservableObject {
    static let shared = Prefs()

    private let d = UserDefaults.standard
    private let imageURL: URL

    @Published var theme: ThemeMode {
        didSet { d.set(theme.rawValue, forKey: "drawnya.theme") }
    }
    @Published var pattern: BGPattern {
        didSet { d.set(pattern.rawValue, forKey: "drawnya.pattern") }
    }
    @Published var tapUndo: Bool {
        didSet { d.set(tapUndo, forKey: "drawnya.tapUndo") }
    }
    @Published var tapRedo: Bool {
        didSet { d.set(tapRedo, forKey: "drawnya.tapRedo") }
    }
    /// 建立房間時預設：其他人加入前需要房主同意
    @Published var requireApproval: Bool {
        didSet { d.set(requireApproval, forKey: "drawnya.requireApproval") }
    }
    /// 網際網路連線用的中繼伺服器位址
    @Published var relayURL: String {
        didSet { d.set(relayURL, forKey: "drawnya.relay") }
    }
    @Published private(set) var bgImage: UIImage? = nil

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Drawnya", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        imageURL = dir.appendingPathComponent("home_bg.jpg")
        theme = ThemeMode(rawValue: d.string(forKey: "drawnya.theme") ?? "") ?? .gray
        pattern = BGPattern(rawValue: d.string(forKey: "drawnya.pattern") ?? "") ?? .blank
        tapUndo = (d.object(forKey: "drawnya.tapUndo") as? Bool) ?? true
        tapRedo = (d.object(forKey: "drawnya.tapRedo") as? Bool) ?? true
        requireApproval = (d.object(forKey: "drawnya.requireApproval") as? Bool) ?? true
        relayURL = d.string(forKey: "drawnya.relay") ?? ""
        if let data = try? Data(contentsOf: imageURL) { bgImage = UIImage(data: data) }
    }

    func setBGImage(_ img: UIImage?) {
        guard let img = img else {
            bgImage = nil
            try? FileManager.default.removeItem(at: imageURL)
            if pattern == .image { pattern = .blank }
            return
        }
        let maxSide: CGFloat = 1600
        let s = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * s, height: img.size.height * s)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }
        try? small.jpegData(compressionQuality: 0.85)?.write(to: imageURL)
        bgImage = small
        pattern = .image
    }
}

/// 主頁背景：以程式畫出的圖案，或使用者自己的圖片
struct PatternBackground: View {
    let pattern: BGPattern
    let image: UIImage?

    var body: some View {
        ZStack {
            Theme.ink
            switch pattern {
            case .blank:
                EmptyView()
            case .image:
                if let img = image {
                    GeometryReader { g in
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: g.size.width, height: g.size.height)
                            .clipped()
                    }
                    Theme.ink.opacity(0.6)
                }
            default:
                Canvas { ctx, size in
                    draw(&ctx, size)
                }
            }
        }
        .ignoresSafeArea()
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let ink = Theme.silver.opacity(0.28)
        let w = size.width, h = size.height
        switch pattern {
        case .dots:
            var y: CGFloat = 14
            while y < h {
                var x: CGFloat = 14
                while x < w {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)), with: .color(ink))
                    x += 28
                }
                y += 28
            }
        case .grid:
            var p = Path()
            var x: CGFloat = 0
            while x <= w { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: h)); x += 32 }
            var y: CGFloat = 0
            while y <= h { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w, y: y)); y += 32 }
            ctx.stroke(p, with: .color(ink), lineWidth: 0.7)
        case .lines:
            var p = Path()
            var x: CGFloat = -h
            while x <= w {
                p.move(to: CGPoint(x: x, y: h))
                p.addLine(to: CGPoint(x: x + h, y: 0))
                x += 22
            }
            ctx.stroke(p, with: .color(ink), lineWidth: 0.8)
        case .cross:
            var p = Path()
            var y: CGFloat = 20
            while y < h {
                var x: CGFloat = 20
                while x < w {
                    p.move(to: CGPoint(x: x - 5, y: y)); p.addLine(to: CGPoint(x: x + 5, y: y))
                    p.move(to: CGPoint(x: x, y: y - 5)); p.addLine(to: CGPoint(x: x, y: y + 5))
                    x += 40
                }
                y += 40
            }
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        case .waves:
            var p = Path()
            var y: CGFloat = 20
            while y < h + 20 {
                p.move(to: CGPoint(x: 0, y: y))
                var x: CGFloat = 0
                while x <= w {
                    p.addLine(to: CGPoint(x: x, y: y + 5 * sin(x / 18)))
                    x += 6
                }
                y += 34
            }
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round))
        default:
            break
        }
    }
}
