import SwiftUI

/// 懷錶造型選色器：色環旋轉選色相、短針選明度、右側弧形滑桿選彩度。
struct ColorWatchView: View {
    @Binding var color: RGB8
    var size: CGFloat = 240

    @State private var theta: Double = -200      // 色環旋轉角度（順時針），色相 = -theta
    @State private var phi: Double = 60          // 短針角度：30°（白）到 330°（黑）
    @State private var sat: Double = 100
    @State private var drag: DragKind? = nil
    @State private var ringLast: Double = 0
    @State private var lastEmitted: RGB8? = nil

    private enum DragKind { case ring, hand, sat }

    private let phiMin = 30.0
    private let phiMax = 330.0
    private let satA0 = 40.0
    private let satA1 = 140.0
    private let satR = 108.0

    private var hue: Double { fmod(fmod(-theta, 360) + 360, 360) }
    private var lightness: Double { 100 - (phi - phiMin) / (phiMax - phiMin) * 100 }

    private func normDeg(_ d: Double) -> Double {
        var x = fmod(d, 360)
        if x > 180 { x -= 360 }
        if x <= -180 { x += 360 }
        return x
    }

    private func satAngle(_ s: Double) -> Double { satA1 - s * (satA1 - satA0) / 100 }

    // 以 12 點為 0°、順時針的極座標，轉成以 200×200 為單位的座標
    private func pt(_ r: Double, _ deg: Double) -> (Double, Double) {
        let a = deg * Double.pi / 180
        return (100 + r * sin(a), 100 - r * cos(a))
    }

    var body: some View {
        let W = size * 1.26
        let k = size / 200
        let ox = (W - size) / 2

        Canvas { ctx, _ in
            func P(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: ox + x * k, y: y * k) }
            func Pp(_ r: Double, _ deg: Double) -> CGPoint { let q = pt(r, deg); return P(q.0, q.1) }
            func arc(_ r: Double, _ a0: Double, _ a1: Double) -> Path {
                var p = Path()
                var a = a0
                p.move(to: Pp(r, a0))
                while a < a1 {
                    a = min(a + 3, a1)
                    p.addLine(to: Pp(r, a))
                }
                return p
            }
            let center = P(100, 100)
            let hueNow = hue
            let l = lightness
            let s = sat
            let cur = hslToRGB(HSL(h: hueNow, s: s, l: l))

            // 錶殼（金色）
            let outer = Path(ellipseIn: CGRect(x: ox, y: 0, width: size, height: size))
            ctx.fill(outer, with: .linearGradient(
                Gradient(colors: [Theme.goldLight, Theme.gold, Theme.goldDark]),
                startPoint: CGPoint(x: ox, y: 0), endPoint: CGPoint(x: ox + size, y: size)))
            let innerCase = Path(ellipseIn: CGRect(x: ox + 4 * k, y: 4 * k, width: size - 8 * k, height: size - 8 * k))
            ctx.fill(innerCase, with: .color(Theme.panel))

            // 色環
            var stops: [Gradient.Stop] = []
            var d = 0.0
            while d <= 360 {
                stops.append(Gradient.Stop(color: hslToRGB(HSL(h: d, s: s, l: l)).color, location: CGFloat(d / 360)))
                d += 10
            }
            let ringMid = 81.0
            let ringPath = Path(ellipseIn: CGRect(x: ox + (100 - ringMid) * k, y: (100 - ringMid) * k,
                                                  width: ringMid * 2 * k, height: ringMid * 2 * k))
            ctx.stroke(ringPath,
                       with: .conicGradient(Gradient(stops: stops), center: center, angle: .degrees(-90 + theta)),
                       lineWidth: 22 * k)
            // 隨色環轉動的刻度
            for i in 0..<36 {
                let a = Double(i) * 10 + theta
                var tick = Path()
                let long = i % 3 == 0
                tick.move(to: Pp(long ? 86.5 : 88.5, a))
                tick.addLine(to: Pp(91.5, a))
                ctx.stroke(tick, with: .color(Color.black.opacity(0.35)),
                           style: StrokeStyle(lineWidth: 1.1 * k, lineCap: .round))
            }
            ctx.stroke(Path(ellipseIn: CGRect(x: ox + 8 * k, y: 8 * k, width: size - 16 * k, height: size - 16 * k)),
                       with: .color(Theme.goldLight.opacity(0.7)), lineWidth: 0.8 * k)

            // 錶盤
            let dial = Path(ellipseIn: CGRect(x: ox + 30 * k, y: 30 * k, width: size - 60 * k, height: size - 60 * k))
            ctx.fill(dial, with: .color(Theme.panelHigh))
            ctx.stroke(dial, with: .color(Theme.gold.opacity(0.55)), lineWidth: 1 * k)

            // 刻度：2–10 點，1 點與 11 點是端點
            for i in 2...10 {
                let a = Double(i) * 30
                let r1 = i % 3 == 0 ? 62.5 : 64.5
                var tk = Path()
                tk.move(to: Pp(r1, a))
                tk.addLine(to: Pp(68, a))
                ctx.stroke(tk, with: .color(Theme.parchment.opacity(0.55)),
                           style: StrokeStyle(lineWidth: 1.2 * k, lineCap: .round))
            }
            let darkDot = Pp(64, 330)
            let lightDot = Pp(64, 30)
            ctx.fill(Path(ellipseIn: CGRect(x: darkDot.x - 2.4 * k, y: darkDot.y - 2.4 * k, width: 4.8 * k, height: 4.8 * k)),
                     with: .color(Color.black))
            ctx.stroke(Path(ellipseIn: CGRect(x: darkDot.x - 2.4 * k, y: darkDot.y - 2.4 * k, width: 4.8 * k, height: 4.8 * k)),
                       with: .color(Theme.parchmentDim), lineWidth: 0.9 * k)
            ctx.fill(Path(ellipseIn: CGRect(x: lightDot.x - 2.4 * k, y: lightDot.y - 2.4 * k, width: 4.8 * k, height: 4.8 * k)),
                     with: .color(Color.white))

            // 短針軌跡
            ctx.stroke(arc(54, phiMin, phiMax), with: .color(Theme.parchment.opacity(0.28)),
                       style: StrokeStyle(lineWidth: 1 * k, lineCap: .round, dash: [0.1 * k, 3 * k]))

            // 長針（固定在 12 點，指著目前色相）
            var longHand = Path()
            longHand.move(to: P(98.9, 117)); longHand.addLine(to: P(101.1, 117))
            longHand.addLine(to: P(100.7, 34)); longHand.addLine(to: P(100, 12))
            longHand.addLine(to: P(99.3, 34)); longHand.closeSubpath()
            ctx.fill(longHand, with: .color(Theme.parchmentDim))
            ctx.stroke(longHand, with: .color(Theme.parchment.opacity(0.9)),
                       style: StrokeStyle(lineWidth: 1.2 * k, lineJoin: .round))

            // 短針
            func rot(_ x: Double, _ y: Double) -> CGPoint {
                let a = phi * Double.pi / 180
                let dx = x - 100, dy = y - 100
                return P(100 + dx * cos(a) - dy * sin(a), 100 + dx * sin(a) + dy * cos(a))
            }
            var shortHand = Path()
            shortHand.move(to: rot(98.5, 110)); shortHand.addLine(to: rot(101.5, 110))
            shortHand.addLine(to: rot(100.8, 51)); shortHand.addLine(to: rot(99.2, 51))
            shortHand.closeSubpath()
            ctx.fill(shortHand, with: .color(Theme.parchmentDim))
            ctx.stroke(shortHand, with: .color(Theme.parchment.opacity(0.9)),
                       style: StrokeStyle(lineWidth: 1.2 * k, lineJoin: .round))
            let bead = rot(100, 46)
            let beadRect = CGRect(x: bead.x - 5.6 * k, y: bead.y - 5.6 * k, width: 11.2 * k, height: 11.2 * k)
            ctx.fill(Path(ellipseIn: beadRect), with: .color(Theme.parchment))
            ctx.stroke(Path(ellipseIn: beadRect), with: .color(Theme.goldDark), lineWidth: 1.4 * k)

            // 中心
            let capRect = CGRect(x: center.x - 6.4 * k, y: center.y - 6.4 * k, width: 12.8 * k, height: 12.8 * k)
            ctx.fill(Path(ellipseIn: capRect), with: .color(cur.color))
            ctx.stroke(Path(ellipseIn: capRect), with: .color(Theme.parchment), lineWidth: 1.5 * k)

            // 彩度滑桿（右側弧形，上 = 鮮豔、下 = 灰）
            let track = arc(satR, satA0, satA1)
            ctx.stroke(track, with: .color(Theme.ink),
                       style: StrokeStyle(lineWidth: 10.5 * k, lineCap: .round))
            ctx.stroke(track, with: .color(Theme.gold.opacity(0.6)),
                       style: StrokeStyle(lineWidth: 11.5 * k, lineCap: .round))
            ctx.stroke(track, with: .color(Theme.ink),
                       style: StrokeStyle(lineWidth: 9.5 * k, lineCap: .round))
            let top = Pp(satR, satA0), bottom = Pp(satR, satA1)
            ctx.stroke(track,
                       with: .linearGradient(Gradient(colors: [hslToRGB(HSL(h: hueNow, s: 100, l: l)).color,
                                                               hslToRGB(HSL(h: hueNow, s: 0, l: l)).color]),
                                             startPoint: CGPoint(x: top.x, y: top.y), endPoint: CGPoint(x: bottom.x, y: bottom.y)),
                       style: StrokeStyle(lineWidth: 6.6 * k, lineCap: .round))
            let sb = Pp(satR, satAngle(s))
            let sbRect = CGRect(x: sb.x - 6.6 * k, y: sb.y - 6.6 * k, width: 13.2 * k, height: 13.2 * k)
            ctx.fill(Path(ellipseIn: sbRect), with: .color(Theme.parchment))
            ctx.stroke(Path(ellipseIn: sbRect), with: .color(Theme.goldDark), lineWidth: 1.6 * k)
        }
        .frame(width: W, height: size)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in handleDrag(v.location, W: W, k: k) }
                .onEnded { _ in drag = nil }
        )
        .onAppear { load(color) }
        .onChange(of: color) { newValue in
            if newValue != lastEmitted { load(newValue) }
        }
    }

    private func load(_ c: RGB8) {
        let h = rgbToHSL(c)
        sat = h.s
        if h.s >= 0.5 { theta = -h.h }
        phi = phiMin + (100 - h.l) / 100 * (phiMax - phiMin)
        lastEmitted = c
    }

    private func emit() {
        theta = fmod(fmod(theta, 360) + 360, 360)
        let c = hslToRGB(HSL(h: hue, s: sat, l: lightness))
        lastEmitted = c
        color = c
    }

    private func handleDrag(_ loc: CGPoint, W: CGFloat, k: CGFloat) {
        let ux = Double((loc.x - W / 2) / k)
        let uy = Double((loc.y - (k * 100)) / k)
        let dist = (ux * ux + uy * uy).squareRoot()
        var a = atan2(ux, -uy) * 180 / Double.pi
        if a < 0 { a += 360 }

        if drag == nil {
            let beadA = phi * Double.pi / 180
            let bx = 46 * sin(beadA), by = -46 * cos(beadA)
            if dist >= 96 && dist <= 124 && a >= 24 && a <= 156 {
                drag = .sat
            } else if ((ux - bx) * (ux - bx) + (uy - by) * (uy - by)).squareRoot() < 19 {
                drag = .hand
            } else if dist >= 68 && dist <= 100 {
                drag = .ring
                ringLast = a
            } else {
                return
            }
        }
        guard let kind = drag else { return }
        switch kind {
        case .sat:
            let mid = (satA0 + satA1) / 2, half = (satA1 - satA0) / 2
            let off = max(-half, min(half, normDeg(a - mid)))
            sat = 50 - off / half * 50
        case .hand:
            if a >= phiMin && a <= phiMax { phi = a } else { phi = phi > 180 ? phiMax : phiMin }
        case .ring:
            theta += normDeg(a - ringLast)
            ringLast = a
        }
        emit()
    }
}
