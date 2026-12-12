import Foundation
import CoreGraphics

/// 色彩混合工具的兩種模式
enum BlendMode: String, Codable, CaseIterable {
    case blur       // 模糊筆刷
    case smudge     // 毛筆混合筆刷

    var title: String { self == .blur ? "模糊" : "毛筆混合" }
}

struct BlendHeader: Codable {
    var id: String
    var layerID: String
    var mode: BlendMode
    var size: Float
    var strength: Float     // 0...1
}

/// 筆劃進行中的共同介面（筆刷／混合）
protocol PaintSession: AnyObject {
    func add(_ pts: [Float]) -> CGRect?
    func finish() -> HistoryRecord?
}

extension StrokeSession: PaintSession {}

/// 色彩混合：直接在目前圖層上塗抹或模糊，用區塊紀錄支援復原與連線同步
final class BlendSession: PaintSession {
    let header: BlendHeader
    let layer: Layer

    private var tiles: [Int: StrokeTile] = [:]
    private var last: (x: Float, y: Float, p: Float)? = nil
    private var carryDist: Float = 0
    private var dirX: Float = 1
    private var dirY: Float = 0

    // 毛筆混合：隨筆刷帶著走的顏色（預乘 RGBA，相對於筆刷中心）
    private let carryR: Int
    private var carry: [Float]
    private var carryReady = false

    private var dx0 = Int.max, dy0 = Int.max, dx1 = Int.min, dy1 = Int.min

    init(header: BlendHeader, layer: Layer) {
        self.header = header
        self.layer = layer
        self.carryR = Int((header.size / 2).rounded(.up)) + 2
        let side = (2 * (Int((header.size / 2).rounded(.up)) + 2) + 1)
        self.carry = header.mode == .smudge ? [Float](repeating: 0, count: side * side * 4) : []
    }

    private func radius(_ p: Float) -> Float { max(1, header.size / 2 * (0.45 + 0.55 * p)) }
    private func strength(_ p: Float) -> Float { min(1, max(0.02, header.strength * (0.4 + 0.6 * p))) }
    private func spacing(_ p: Float) -> Float { max(1, radius(p) * 2 * 0.1) }

    @discardableResult
    func add(_ pts: [Float]) -> CGRect? {
        dx0 = Int.max; dy0 = Int.max; dx1 = Int.min; dy1 = Int.min
        var i = 0
        while i + 2 < pts.count {
            addPoint(x: pts[i], y: pts[i + 1], p: min(max(pts[i + 2], 0), 1))
            i += 3
        }
        if dx0 > dx1 { return nil }
        return CGRect(x: dx0, y: dy0, width: dx1 - dx0 + 1, height: dy1 - dy0 + 1)
    }

    private func addPoint(x: Float, y: Float, p: Float) {
        guard let l = last else {
            dab(cx: x, cy: y, p: p)
            last = (x, y, p)
            carryDist = spacing(p)
            return
        }
        let dx = x - l.x
        let dy = y - l.y
        let dist = (dx * dx + dy * dy).squareRoot()
        if dist < 0.0001 { return }
        dirX = dx / dist
        dirY = dy / dist
        var next = carryDist
        while next <= dist {
            let t = next / dist
            let pp = l.p + (p - l.p) * t
            dab(cx: l.x + dx * t, cy: l.y + dy * t, p: pp)
            next += spacing(pp)
        }
        carryDist = next - dist
        last = (x, y, p)
    }

    private func tileAt(_ tx: Int, _ ty: Int) -> StrokeTile {
        let key = ty * 100_000 + tx
        if let t = tiles[key] { return t }
        let t = StrokeTile(layer: layer, tx: tx, ty: ty)
        tiles[key] = t
        return t
    }

    private func dab(cx: Float, cy: Float, p: Float) {
        let r = radius(p)
        let str = strength(p)
        let lw = layer.width
        let x0 = max(0, Int((cx - r - 1).rounded(.down)))
        let x1 = min(lw - 1, Int((cx + r + 1).rounded(.up)))
        let y0 = max(0, Int((cy - r - 1).rounded(.down)))
        let y1 = min(layer.height - 1, Int((cy + r + 1).rounded(.up)))
        if x0 > x1 || y0 > y1 { return }
        dx0 = min(dx0, x0); dy0 = min(dy0, y0); dx1 = max(dx1, x1); dy1 = max(dy1, y1)

        // 改動之前，先把會碰到的區塊存起來（復原用）
        for ty in (y0 / kTile)...(y1 / kTile) {
            for tx in (x0 / kTile)...(x1 / kTile) { _ = tileAt(tx, ty) }
        }

        let bw = x1 - x0 + 1
        let bh = y1 - y0 + 1
        var src = [UInt8](repeating: 0, count: bw * bh * 4)
        src.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            for row in 0..<bh {
                memcpy(base + row * bw * 4, layer.data + ((y0 + row) * lw + x0) * 4, bw * 4)
            }
        }

        let inner = r * 0.3
        let soft = max(r - inner, 0.001)
        let out = layer.data

        if header.mode == .blur {
            let kr = max(1, min(4, Int(r / 6)))
            let blurred = BlendSession.boxBlur(src, bw, bh, kr)
            for y in y0...y1 {
                let ddy = (Float(y) + 0.5) - cy
                for x in x0...x1 {
                    let ddx = (Float(x) + 0.5) - cx
                    let d = (ddx * ddx + ddy * ddy).squareRoot()
                    if d >= r { continue }
                    var cov: Float = 1
                    if d > inner {
                        let t = (r - d) / soft
                        cov = t * t * (3 - 2 * t)
                    }
                    let a = cov * str
                    let si = ((y - y0) * bw + (x - x0)) * 4
                    let li = (y * lw + x) * 4
                    for c in 0..<4 {
                        let s0 = Float(src[si + c])
                        let b0 = Float(blurred[si + c])
                        out[li + c] = UInt8(min(255, max(0, s0 + (b0 - s0) * a + 0.5)))
                    }
                }
            }
        } else {
            let icx = Int(cx.rounded())
            let icy = Int(cy.rounded())
            let side = 2 * carryR + 1
            if !carryReady {
                // 第一下只吸取顏色，不改動畫面
                for y in y0...y1 {
                    for x in x0...x1 {
                        let ix = x - icx + carryR, iy = y - icy + carryR
                        if ix < 0 || iy < 0 || ix >= side || iy >= side { continue }
                        let si = ((y - y0) * bw + (x - x0)) * 4
                        let ci = (iy * side + ix) * 4
                        for c in 0..<4 { carry[ci + c] = Float(src[si + c]) }
                    }
                }
                carryReady = true
                return
            }
            let pick: Float = 0.16
            for y in y0...y1 {
                let ddy = (Float(y) + 0.5) - cy
                for x in x0...x1 {
                    let ddx = (Float(x) + 0.5) - cx
                    let d = (ddx * ddx + ddy * ddy).squareRoot()
                    if d >= r { continue }
                    let ix = x - icx + carryR, iy = y - icy + carryR
                    if ix < 0 || iy < 0 || ix >= side || iy >= side { continue }
                    var cov: Float = 1
                    if d > inner {
                        let t = (r - d) / soft
                        cov = t * t * (3 - 2 * t)
                    }
                    // 沿著移動方向的鬃毛紋路
                    let perp = ddx * (-dirY) + ddy * dirX
                    let bristle = 0.4 + 0.6 * noise(Int((perp / 1.4).rounded(.down)), 913)
                    let a = min(1, cov * str * bristle)
                    let si = ((y - y0) * bw + (x - x0)) * 4
                    let li = (y * lw + x) * 4
                    let ci = (iy * side + ix) * 4
                    for c in 0..<4 {
                        let cur = Float(src[si + c])
                        let cv = carry[ci + c]
                        out[li + c] = UInt8(min(255, max(0, cur * (1 - a) + cv * a + 0.5)))
                        carry[ci + c] = cv + (cur - cv) * pick
                    }
                }
            }
        }
    }

    /// 方形模糊（水平＋垂直），邊緣取最近的像素
    private static func boxBlur(_ src: [UInt8], _ w: Int, _ h: Int, _ r: Int) -> [UInt8] {
        let n = 2 * r + 1
        var tmp = [UInt8](repeating: 0, count: src.count)
        var out = [UInt8](repeating: 0, count: src.count)
        src.withUnsafeBufferPointer { s in
            tmp.withUnsafeMutableBufferPointer { t in
                for y in 0..<h {
                    for x in 0..<w {
                        for c in 0..<4 {
                            var sum = 0
                            for k in -r...r {
                                let xx = min(max(x + k, 0), w - 1)
                                sum += Int(s[(y * w + xx) * 4 + c])
                            }
                            t[(y * w + x) * 4 + c] = UInt8(sum / n)
                        }
                    }
                }
            }
        }
        tmp.withUnsafeBufferPointer { t in
            out.withUnsafeMutableBufferPointer { o in
                for y in 0..<h {
                    for x in 0..<w {
                        for c in 0..<4 {
                            var sum = 0
                            for k in -r...r {
                                let yy = min(max(y + k, 0), h - 1)
                                sum += Int(t[(yy * w + x) * 4 + c])
                            }
                            o[(y * w + x) * 4 + c] = UInt8(sum / n)
                        }
                    }
                }
            }
        }
        return out
    }

    func finish() -> HistoryRecord? {
        if tiles.isEmpty { return nil }
        var patches: [TilePatch] = []
        for (_, t) in tiles {
            let n = t.w * t.h * 4
            let before = Array(UnsafeBufferPointer(start: t.orig, count: n))
            let after = layer.readTile(t.tx, t.ty)
            patches.append(TilePatch(tx: t.tx, ty: t.ty, before: before, after: after))
        }
        return HistoryRecord(id: header.id, layerID: layer.id, patches: patches)
    }
}
