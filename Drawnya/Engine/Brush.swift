import Foundation
import CoreGraphics

enum BrushKind: String, Codable, CaseIterable {
    case pen, pencil, marker, airbrush, ink, crayon

    var title: String {
        switch self {
        case .pen: return "鋼筆"
        case .pencil: return "鉛筆"
        case .marker: return "麥克筆"
        case .airbrush: return "噴槍"
        case .ink: return "毛筆"
        case .crayon: return "蠟筆"
        }
    }

    /// 0 = 全軟邊、1 = 硬邊
    var hardness: Float {
        switch self {
        case .pen, .marker, .ink: return 1
        case .pencil: return 0.85
        case .crayon: return 0.7
        case .airbrush: return 0
        }
    }

    /// 筆跡點距（以直徑的比例）
    var spacing: Float {
        switch self {
        case .pen, .marker, .ink: return 0.07
        case .pencil: return 0.1
        case .crayon: return 0.12
        case .airbrush: return 0.1
        }
    }

    /// 單一筆劃內重疊是否累加（噴槍、鉛筆、蠟筆會）
    var buildUp: Bool {
        switch self {
        case .pencil, .airbrush, .crayon: return true
        default: return false
        }
    }

    var texture: Float {
        switch self {
        case .pencil: return 0.5
        case .crayon: return 0.7
        default: return 0
        }
    }

    var textureCell: Int { self == .crayon ? 2 : 1 }

    func sizeFactor(_ p: Float) -> Float {
        switch self {
        case .pen: return 0.35 + 0.65 * p
        case .pencil: return 0.7 + 0.3 * p
        case .marker, .airbrush: return 1
        case .ink: return 0.12 + 0.88 * powf(p, 1.2)
        case .crayon: return 0.75 + 0.25 * p
        }
    }

    func flow(_ p: Float) -> Float {
        switch self {
        case .pencil: return 0.2 * (0.4 + 0.6 * p)
        case .airbrush: return 0.12 * (0.4 + 0.6 * p)
        case .crayon: return 0.4
        default: return 1
        }
    }
}

struct BrushSettings: Codable, Equatable {
    var kind: BrushKind = .pen
    var size: Double = 12
    var opacity: Double = 1
    var smoothing: Bool = true
    var smoothStrength: Double = 0.5
    var antialias: Bool = true
    var pressure: Bool = true
}

/// 筆劃的固定參數（連線時傳給對方）
struct StrokeHeader: Codable {
    var id: String
    var layerID: String
    var kind: BrushKind
    var size: Float
    var opacity: Float
    var r: UInt8
    var g: UInt8
    var b: UInt8
    var erase: Bool
    var aa: Bool
}

@inline(__always)
private func noise(_ x: Int, _ y: Int) -> Float {
    var h = UInt32(truncatingIfNeeded: x) &* 374761393 &+ UInt32(truncatingIfNeeded: y) &* 668265263
    h = (h ^ (h >> 13)) &* 1274126177
    h ^= (h >> 16)
    return Float(h & 0xFFFF) / 65535
}

final class StrokeTile {
    let tx: Int
    let ty: Int
    let w: Int
    let h: Int
    let orig: UnsafeMutablePointer<UInt8>
    let mask: UnsafeMutablePointer<Float>

    init(layer: Layer, tx: Int, ty: Int) {
        self.tx = tx
        self.ty = ty
        let d = layer.tileDims(tx, ty)
        self.w = d.w
        self.h = d.h
        let n = max(1, d.w * d.h)
        orig = UnsafeMutablePointer<UInt8>.allocate(capacity: n * 4)
        mask = UnsafeMutablePointer<Float>.allocate(capacity: n)
        mask.initialize(repeating: 0, count: n)
        let bytes = layer.readTile(tx, ty)
        bytes.withUnsafeBufferPointer { buf in
            if let base = buf.baseAddress, bytes.count >= n * 4 {
                orig.initialize(from: base, count: n * 4)
            } else {
                orig.initialize(repeating: 0, count: n * 4)
            }
        }
    }

    deinit {
        orig.deallocate()
        mask.deallocate()
    }
}

/// 一筆畫的繪製過程。自己畫與對方傳來的筆劃共用同一份程式，所以兩邊看到的結果一致。
final class StrokeSession {
    let header: StrokeHeader
    let layer: Layer
    private var tiles: [Int: StrokeTile] = [:]
    private var last: (x: Float, y: Float, p: Float)? = nil
    private var carry: Float = 0

    // 本次呼叫弄髒的範圍
    private var dx0 = Int.max, dy0 = Int.max, dx1 = Int.min, dy1 = Int.min

    init(header: StrokeHeader, layer: Layer) {
        self.header = header
        self.layer = layer
    }

    private func radius(_ p: Float) -> Float {
        max(0.5, header.size / 2 * header.kind.sizeFactor(p))
    }

    private func spacing(_ p: Float) -> Float {
        max(0.7, radius(p) * 2 * header.kind.spacing)
    }

    /// pts 為 x, y, 壓力 三個一組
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
            stamp(cx: x, cy: y, p: p)
            last = (x, y, p)
            carry = spacing(p)
            return
        }
        let dx = x - l.x
        let dy = y - l.y
        let dist = (dx * dx + dy * dy).squareRoot()
        if dist < 0.0001 { return }
        var next = carry
        while next <= dist {
            let t = next / dist
            let pp = l.p + (p - l.p) * t
            stamp(cx: l.x + dx * t, cy: l.y + dy * t, p: pp)
            next += spacing(pp)
        }
        carry = next - dist
        last = (x, y, p)
    }

    private func tileAt(_ tx: Int, _ ty: Int) -> StrokeTile {
        let key = ty * 100_000 + tx
        if let t = tiles[key] { return t }
        let t = StrokeTile(layer: layer, tx: tx, ty: ty)
        tiles[key] = t
        return t
    }

    private func stamp(cx: Float, cy: Float, p: Float) {
        let kind = header.kind
        let r = radius(p)
        let flow = kind.flow(p)
        let hardness = kind.hardness
        let buildUp = kind.buildUp
        let texture = kind.texture
        let cell = kind.textureCell
        let erase = header.erase
        let aa = header.aa
        let opacity = header.opacity
        let cr = Float(header.r), cg = Float(header.g), cb = Float(header.b)

        let pad: Float = 1.5
        let x0 = max(0, Int((cx - r - pad).rounded(.down)))
        let x1 = min(layer.width - 1, Int((cx + r + pad).rounded(.up)))
        let y0 = max(0, Int((cy - r - pad).rounded(.down)))
        let y1 = min(layer.height - 1, Int((cy + r + pad).rounded(.up)))
        if x0 > x1 || y0 > y1 { return }

        dx0 = min(dx0, x0); dy0 = min(dy0, y0); dx1 = max(dx1, x1); dy1 = max(dy1, y1)

        let inner = r * hardness
        let soft = max(r - inner, 0.001)
        let lw = layer.width
        let out = layer.data

        for ty in (y0 / kTile)...(y1 / kTile) {
            for tx in (x0 / kTile)...(x1 / kTile) {
                let tile = tileAt(tx, ty)
                let ox = tx * kTile
                let oy = ty * kTile
                let px0 = max(x0, ox), px1 = min(x1, ox + tile.w - 1)
                let py0 = max(y0, oy), py1 = min(y1, oy + tile.h - 1)
                if px0 > px1 || py0 > py1 { continue }
                for y in py0...py1 {
                    let ddy = (Float(y) + 0.5) - cy
                    for x in px0...px1 {
                        let ddx = (Float(x) + 0.5) - cx
                        let d = (ddx * ddx + ddy * ddy).squareRoot()
                        var cov: Float
                        if hardness >= 0.99 {
                            cov = aa ? min(max(r - d + 0.5, 0), 1) : (d <= r ? 1 : 0)
                        } else if d <= inner {
                            cov = 1
                        } else if d >= r {
                            cov = 0
                        } else {
                            let t = (r - d) / soft
                            cov = t * t * (3 - 2 * t)
                        }
                        if !aa && cov > 0 { cov = cov >= 0.5 ? 1 : 0 }
                        if cov <= 0 { continue }
                        if texture > 0 {
                            let n = noise(x / cell, y / cell)
                            cov *= 1 - texture * (1 - n)
                        }
                        let a = cov * flow
                        let mi = (y - oy) * tile.w + (x - ox)
                        var m = tile.mask[mi]
                        if buildUp {
                            m = m + a - m * a
                        } else if a > m {
                            m = a
                        } else {
                            continue
                        }
                        tile.mask[mi] = m

                        let A = m * opacity
                        let inv = 1 - A
                        let oi = mi * 4
                        let li = (y * lw + x) * 4
                        if erase {
                            out[li] = UInt8(min(255, Float(tile.orig[oi]) * inv + 0.5))
                            out[li + 1] = UInt8(min(255, Float(tile.orig[oi + 1]) * inv + 0.5))
                            out[li + 2] = UInt8(min(255, Float(tile.orig[oi + 2]) * inv + 0.5))
                            out[li + 3] = UInt8(min(255, Float(tile.orig[oi + 3]) * inv + 0.5))
                        } else {
                            out[li] = UInt8(min(255, Float(tile.orig[oi]) * inv + cr * A + 0.5))
                            out[li + 1] = UInt8(min(255, Float(tile.orig[oi + 1]) * inv + cg * A + 0.5))
                            out[li + 2] = UInt8(min(255, Float(tile.orig[oi + 2]) * inv + cb * A + 0.5))
                            out[li + 3] = UInt8(min(255, Float(tile.orig[oi + 3]) * inv + 255 * A + 0.5))
                        }
                    }
                }
            }
        }
    }

    /// 結束一筆，產生復原用紀錄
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
