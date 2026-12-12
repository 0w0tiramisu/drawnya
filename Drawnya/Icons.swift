import SwiftUI

/// 所有圖示都用向量路徑繪製，線條端點與轉角一律圓角。
enum DIconKind: String, CaseIterable {
    case brush, eraser, bucket, undo, redo, layers, plus, trash, copy
    case eye, eyeOff, chevronLeft, chevronUp, chevronDown, close, check
    case user, ban, download, sliders, bluetooth, network, hash, image
    case palette, map, stylus, finger, home, leave, frame, nib
    case gear, lock, share, upload, more, blend, picker, globe
}

private let iconPaths: [DIconKind: String] = [
    .brush: "M 19.5 4.5 L 11.5 12.5 M 9 13 C 6.5 13 5.5 15 5.5 16.5 C 5.5 18 4.5 19 3.5 19.5 C 6 20.8 10 20.3 11.5 17.8 C 12.3 16.5 12 14.8 11 13.8 C 10.4 13.2 9.7 13 9 13 Z",
    .eraser: "M 3.8 13.2 L 12.2 4.8 C 12.8 4.2 13.7 4.2 14.3 4.8 L 19.2 9.7 C 19.8 10.3 19.8 11.2 19.2 11.8 L 11 20 L 7 20 L 3.8 16.8 C 3.2 16.2 3.2 13.8 3.8 13.2 Z M 8 9 L 15 16 M 11 20 L 20.5 20",
    .bucket: "M 4 12 L 11 5 L 18 12 L 12 18 C 11.2 18.8 9.8 18.8 9 18 L 4 13 C 3.6 12.6 3.6 12.4 4 12 Z M 4.5 12.5 L 17.5 12.5 M 20 14.5 C 20 14.5 18.3 16.7 18.3 17.8 C 18.3 18.8 19 19.5 20 19.5 C 21 19.5 21.7 18.8 21.7 17.8 C 21.7 16.7 20 14.5 20 14.5 Z",
    .undo: "M 9 8 L 4.5 12.5 L 9 17 M 5 12.5 L 15 12.5 C 18.3 12.5 20 14.7 20 17.5",
    .redo: "M 15 8 L 19.5 12.5 L 15 17 M 19 12.5 L 9 12.5 C 5.7 12.5 4 14.7 4 17.5",
    .layers: "M 12 3.5 L 21 8.5 L 12 13.5 L 3 8.5 Z M 3 12.5 L 12 17.5 L 21 12.5 M 3 16.5 L 12 21.5 L 21 16.5",
    .plus: "M 12 5 L 12 19 M 5 12 L 19 12",
    .trash: "M 4 7 L 20 7 M 9 7 L 9 4.5 C 9 4.2 9.2 4 9.5 4 L 14.5 4 C 14.8 4 15 4.2 15 4.5 L 15 7 M 6 7 L 7 19.5 C 7.05 20.3 7.7 21 8.5 21 L 15.5 21 C 16.3 21 16.95 20.3 17 19.5 L 18 7 M 10 11 L 10 17 M 14 11 L 14 17",
    .copy: "R 8 8 12 12 2.5 M 16 8 L 16 6.5 C 16 5.1 14.9 4 13.5 4 L 6.5 4 C 5.1 4 4 5.1 4 6.5 L 4 13.5 C 4 14.9 5.1 16 6.5 16 L 8 16",
    .eye: "M 2.5 12 C 5 7.5 8.5 5.5 12 5.5 C 15.5 5.5 19 7.5 21.5 12 C 19 16.5 15.5 18.5 12 18.5 C 8.5 18.5 5 16.5 2.5 12 Z O 12 12 3",
    .eyeOff: "M 2.5 12 C 5 7.5 8.5 5.5 12 5.5 C 15.5 5.5 19 7.5 21.5 12 C 19 16.5 15.5 18.5 12 18.5 C 8.5 18.5 5 16.5 2.5 12 Z O 12 12 3 M 4 4 L 20 20",
    .chevronLeft: "M 15 5 L 8 12 L 15 19",
    .chevronUp: "M 5 15 L 12 8 L 19 15",
    .chevronDown: "M 5 9 L 12 16 L 19 9",
    .close: "M 6 6 L 18 18 M 18 6 L 6 18",
    .check: "M 5 12.5 L 10 17.5 L 19 7",
    .user: "O 12 8.5 3.8 M 4.5 20 C 4.5 15.8 7.8 13.5 12 13.5 C 16.2 13.5 19.5 15.8 19.5 20",
    .ban: "O 12 12 8.5 M 6 6 L 18 18",
    .download: "M 12 4 L 12 15 M 7.5 10.5 L 12 15 L 16.5 10.5 M 4.5 15.5 L 4.5 18 C 4.5 19.1 5.4 20 6.5 20 L 17.5 20 C 18.6 20 19.5 19.1 19.5 18 L 19.5 15.5",
    .sliders: "M 4 8 L 20 8 M 4 16 L 20 16 O 9 8 2.2 O 15 16 2.2",
    .bluetooth: "M 7 8 L 17 16 L 12 20.5 L 12 3.5 L 17 8 L 7 16",
    .network: "M 3 9.5 C 8 5 16 5 21 9.5 M 6 13 C 9.5 10 14.5 10 18 13 M 9 16.5 C 11 15 13 15 15 16.5 O 12 19.5 0.5",
    .hash: "M 9 4 L 7.5 20 M 16.5 4 L 15 20 M 4.5 9 L 20 9 M 4 15 L 19.5 15",
    .image: "R 3.5 4.5 17 15 3 O 9 10 1.6 M 4 17.5 L 9.5 13 L 13 16 L 15.5 14 L 20 18",
    .palette: "M 12 3.5 C 7 3.5 3 7.2 3 12 C 3 16.8 7 20.5 11.5 20.5 C 13 20.5 13.8 19.6 13.8 18.6 C 13.8 17.5 13 17 13 16 C 13 15 13.8 14.4 14.8 14.4 L 17.5 14.4 C 19.5 14.4 21 13 21 11 C 21 6.8 17 3.5 12 3.5 Z O 7.5 11.5 1 O 10.5 7.8 1 O 15 8 1",
    .map: "M 3.5 6.5 L 9 4 L 15 6.5 L 20.5 4 L 20.5 17.5 L 15 20 L 9 17.5 L 3.5 20 Z M 9 4 L 9 17.5 M 15 6.5 L 15 20",
    .stylus: "M 4 20 L 5 15.5 L 16.5 4 C 17.3 3.2 18.7 3.2 19.5 4 L 20 4.5 C 20.8 5.3 20.8 6.7 20 7.5 L 8.5 19 Z M 14 6.5 L 17.5 10",
    .finger: "M 9 11 L 9 5.5 C 9 4.1 11.5 4.1 11.5 5.5 L 11.5 10 L 11.5 9 C 11.5 7.8 14 7.8 14 9 L 14 10 C 14 8.9 16.5 8.9 16.5 10 L 16.5 11 C 16.5 10 19 10 19 11 L 19 15 C 19 18.5 16.5 21 13 21 L 11.5 21 C 9.5 21 8 20 7 18.5 L 4.5 14.5 C 3.8 13.4 5.2 12.2 6.4 13 L 9 15.5",
    .home: "M 4 11 L 12 4 L 20 11 M 6 9.5 L 6 19.5 L 18 19.5 L 18 9.5",
    .leave: "M 10 5 L 6.5 5 C 5.1 5 4 6.1 4 7.5 L 4 16.5 C 4 17.9 5.1 19 6.5 19 L 10 19 M 14 8 L 18 12 L 14 16 M 18 12 L 9.5 12",
    .frame: "R 3.5 3.5 17 17 4 R 7.5 7.5 9 9 2",
    .gear: "O 12 12 3 O 12 12 6.8 M 12 2.5 L 12 5.2 M 12 18.8 L 12 21.5 M 2.5 12 L 5.2 12 M 18.8 12 L 21.5 12 M 5.3 5.3 L 7.2 7.2 M 16.8 16.8 L 18.7 18.7 M 18.7 5.3 L 16.8 7.2 M 7.2 16.8 L 5.3 18.7",
    .lock: "R 5 10.5 14 10 2.5 M 8 10.5 L 8 8 C 8 5.5 9.8 4 12 4 C 14.2 4 16 5.5 16 8 L 16 10.5 O 12 15.5 1.2",
    .share: "M 12 14 L 12 3.5 M 8 7 L 12 3.5 L 16 7 M 8.5 11 L 6.5 11 C 5.1 11 4 12.1 4 13.5 L 4 18 C 4 19.4 5.1 20.5 6.5 20.5 L 17.5 20.5 C 18.9 20.5 20 19.4 20 18 L 20 13.5 C 20 12.1 18.9 11 17.5 11 L 15.5 11",
    .upload: "M 12 15 L 12 4 M 7.5 8.5 L 12 4 L 16.5 8.5 M 4.5 15.5 L 4.5 18 C 4.5 19.1 5.4 20 6.5 20 L 17.5 20 C 18.6 20 19.5 19.1 19.5 18 L 19.5 15.5",
    .more: "O 6 12 1.1 O 12 12 1.1 O 18 12 1.1",
    .blend: "M 12 3 C 12 3 5.5 10 5.5 14.5 C 5.5 18.1 8.4 21 12 21 C 15.6 21 18.5 18.1 18.5 14.5 C 18.5 10 12 3 12 3 Z M 8.5 15 C 10 13.5 11.5 16.5 15.5 14.5",
    .picker: "M 4 20 L 5 16.5 L 13.2 8.3 L 15.7 10.8 L 7.5 19 Z M 12 9.5 L 14.5 12 M 14.5 5.5 L 18.5 9.5 M 16 4.5 C 17 3.5 19 3.5 20 4.5 C 21 5.5 21 7.5 20 8.5 L 18.5 9.5 L 14.5 5.5 L 16 4.5 Z",
    .globe: "O 12 12 8.5 M 3.5 12 L 20.5 12 M 12 3.5 C 8.5 7 8.5 17 12 20.5 M 12 3.5 C 15.5 7 15.5 17 12 20.5",
    .nib: "M 12 3 C 11.5 6 7 8 7 12.5 C 7 15.5 10 18 12 21 C 14 18 17 15.5 17 12.5 C 17 8 12.5 6 12 3 Z O 12 12 1.5 M 12 13.5 L 12 21",
]

/// 解析簡化的路徑字串（座標系 24×24）。
/// M x y / L x y / C x1 y1 x2 y2 x y / Z / O cx cy r（圓）/ R x y w h r（圓角矩形）
func parseIconPath(_ d: String) -> Path {
    var path = Path()
    let t = d.split(separator: " ").map(String.init)
    var i = 0
    func num(_ k: Int) -> CGFloat {
        guard k < t.count, let v = Double(t[k]) else { return 0 }
        return CGFloat(v)
    }
    while i < t.count {
        switch t[i] {
        case "M":
            path.move(to: CGPoint(x: num(i + 1), y: num(i + 2))); i += 3
        case "L":
            path.addLine(to: CGPoint(x: num(i + 1), y: num(i + 2))); i += 3
        case "C":
            path.addCurve(to: CGPoint(x: num(i + 5), y: num(i + 6)),
                          control1: CGPoint(x: num(i + 1), y: num(i + 2)),
                          control2: CGPoint(x: num(i + 3), y: num(i + 4))); i += 7
        case "Z":
            path.closeSubpath(); i += 1
        case "O":
            let r = num(i + 3)
            path.addEllipse(in: CGRect(x: num(i + 1) - r, y: num(i + 2) - r, width: r * 2, height: r * 2)); i += 4
        case "R":
            let r = num(i + 5)
            path.addRoundedRect(in: CGRect(x: num(i + 1), y: num(i + 2), width: num(i + 3), height: num(i + 4)),
                                cornerSize: CGSize(width: r, height: r)); i += 6
        default:
            i += 1
        }
    }
    return path
}

struct IconShape: Shape {
    let kind: DIconKind
    func path(in rect: CGRect) -> Path {
        let base = parseIconPath(iconPaths[kind] ?? "")
        let s = min(rect.width, rect.height) / 24
        return base.applying(CGAffineTransform(scaleX: s, y: s))
    }
}

struct DIcon: View {
    let kind: DIconKind
    var size: CGFloat = 22
    var color: Color = Theme.fg

    var body: some View {
        IconShape(kind: kind)
            .stroke(color, style: StrokeStyle(lineWidth: max(1.4, size / 24 * 1.8), lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}
