import Foundation

struct FillParams: Codable {
    var layerID: String
    var x: Int
    var y: Int
    var tolerance: Float      // 0...1
    var gap: Int              // 封閉間隙（像素）
    var opacity: Float
    var r: UInt8
    var g: UInt8
    var b: UInt8
    var erase: Bool
    var sampleAll: Bool
}

struct FillResult {
    var mask: [UInt8]     // w*h，1 = 要填
    var rect: IRect
}

enum FillEngine {
    /// src 為預乘 RGBA（w*h*4）
    static func computeMask(src: [UInt8], w: Int, h: Int, x: Int, y: Int,
                            tolerance: Float, gap: Int) -> FillResult? {
        guard x >= 0, y >= 0, x < w, y < h, src.count >= w * h * 4 else { return nil }
        let n = w * h
        let seed = y * w + x
        let thresh = Int((tolerance * 255).rounded())

        // 1. 與起點顏色相近的像素
        var match = [UInt8](repeating: 0, count: n)
        src.withUnsafeBufferPointer { s in
            let sp = seed * 4
            let s0 = Int(s[sp]), s1 = Int(s[sp + 1]), s2 = Int(s[sp + 2]), s3 = Int(s[sp + 3])
            match.withUnsafeMutableBufferPointer { m in
                for i in 0..<n {
                    let p = i * 4
                    let d0 = abs(Int(s[p]) - s0)
                    let d1 = abs(Int(s[p + 1]) - s1)
                    let d2 = abs(Int(s[p + 2]) - s2)
                    let d3 = abs(Int(s[p + 3]) - s3)
                    if max(max(d0, d1), max(d2, d3)) <= thresh { m[i] = 1 }
                }
            }
        }

        // 2. 封閉間隙：先把區域往內縮，從縮小後的區域填色，再向外長回來
        var region = match
        var useGap = false
        let r = (gap + 1) / 2
        if r > 0 {
            let hit = existsWithin(match, w: w, h: h, r: r, value: 0)
            var eroded = [UInt8](repeating: 0, count: n)
            for i in 0..<n { eroded[i] = hit[i] == 0 ? 1 : 0 }
            if eroded[seed] != 0 {
                region = eroded
                useGap = true
            }
        }

        // 3. 掃描線填色
        var filled = [UInt8](repeating: 0, count: n)
        var stack: [Int] = [seed]
        region.withUnsafeBufferPointer { reg in
            filled.withUnsafeMutableBufferPointer { fil in
                while let i = stack.popLast() {
                    if fil[i] != 0 || reg[i] == 0 { continue }
                    let yy = i / w
                    let row = yy * w
                    var xl = i - row
                    var xr = xl
                    while xl > 0 && reg[row + xl - 1] != 0 && fil[row + xl - 1] == 0 { xl -= 1 }
                    while xr < w - 1 && reg[row + xr + 1] != 0 && fil[row + xr + 1] == 0 { xr += 1 }
                    for xx in xl...xr { fil[row + xx] = 1 }
                    for ny in [yy - 1, yy + 1] {
                        if ny < 0 || ny >= h { continue }
                        let nrow = ny * w
                        var inRun = false
                        for xx in xl...xr {
                            let ok = reg[nrow + xx] != 0 && fil[nrow + xx] == 0
                            if ok && !inRun {
                                stack.append(nrow + xx)
                                inRun = true
                            } else if !ok {
                                inRun = false
                            }
                        }
                    }
                }
            }
        }

        // 4. 向外長回來（不超出原本相近的範圍）
        var result = filled
        if useGap {
            let grown = existsWithin(filled, w: w, h: h, r: r, value: 1)
            for i in 0..<n { result[i] = (grown[i] != 0 && match[i] != 0) ? 1 : 0 }
        }

        // 範圍
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for yy in 0..<h {
            let row = yy * w
            var any = false
            var rl = w, rr = -1
            for xx in 0..<w where result[row + xx] != 0 {
                any = true
                if xx < rl { rl = xx }
                if xx > rr { rr = xx }
            }
            if any {
                if yy < y0 { y0 = yy }
                if yy > y1 { y1 = yy }
                if rl < x0 { x0 = rl }
                if rr > x1 { x1 = rr }
            }
        }
        if x1 < 0 { return nil }
        return FillResult(mask: result, rect: IRect(x0: x0, y0: y0, x1: x1, y1: y1))
    }

    /// 以方形視窗（半徑 r）檢查範圍內是否存在值為 value 的像素；回傳 1/0
    static func existsWithin(_ a: [UInt8], w: Int, h: Int, r: Int, value: UInt8) -> [UInt8] {
        var tmp = [UInt8](repeating: 0, count: w * h)
        var out = [UInt8](repeating: 0, count: w * h)
        var dist = [Int32](repeating: 0, count: max(w, h))
        a.withUnsafeBufferPointer { src in
            tmp.withUnsafeMutableBufferPointer { dst in
                for y in 0..<h {
                    line(src.baseAddress! + y * w, dst.baseAddress! + y * w, count: w, step: 1, r: r, value: value, dist: &dist)
                }
            }
        }
        tmp.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for x in 0..<w {
                    line(src.baseAddress! + x, dst.baseAddress! + x, count: h, step: w, r: r, value: 1, dist: &dist)
                }
            }
        }
        return out
    }

    private static func line(_ src: UnsafePointer<UInt8>, _ dst: UnsafeMutablePointer<UInt8>,
                             count: Int, step: Int, r: Int, value: UInt8, dist: inout [Int32]) {
        let far: Int32 = 1_000_000
        var lastHit: Int32 = -far
        for i in 0..<count {
            if src[i * step] == value { lastHit = Int32(i) }
            dist[i] = Int32(i) - lastHit
        }
        lastHit = far * 2
        var i = count - 1
        while i >= 0 {
            if src[i * step] == value { lastHit = Int32(i) }
            let right = lastHit - Int32(i)
            let d = min(dist[i], right)
            dst[i * step] = d <= Int32(r) ? 1 : 0
            i -= 1
        }
    }

    /// 把填色結果寫入圖層，回傳復原紀錄
    static func apply(_ res: FillResult, to layer: Layer, id: String, params p: FillParams) -> HistoryRecord {
        let w = layer.width
        let rc = res.rect
        let txa = rc.x0 / kTile, txb = rc.x1 / kTile, tya = rc.y0 / kTile, tyb = rc.y1 / kTile
        var befores: [(Int, Int, [UInt8])] = []
        for ty in tya...tyb {
            for tx in txa...txb {
                befores.append((tx, ty, layer.readTile(tx, ty)))
            }
        }
        let A = p.opacity
        let inv = 1 - A
        let cr = Float(p.r), cg = Float(p.g), cb = Float(p.b)
        let out = layer.data
        for y in rc.y0...rc.y1 {
            for x in rc.x0...rc.x1 where res.mask[y * w + x] != 0 {
                let li = (y * w + x) * 4
                if p.erase {
                    out[li] = UInt8(min(255, Float(out[li]) * inv + 0.5))
                    out[li + 1] = UInt8(min(255, Float(out[li + 1]) * inv + 0.5))
                    out[li + 2] = UInt8(min(255, Float(out[li + 2]) * inv + 0.5))
                    out[li + 3] = UInt8(min(255, Float(out[li + 3]) * inv + 0.5))
                } else {
                    out[li] = UInt8(min(255, Float(out[li]) * inv + cr * A + 0.5))
                    out[li + 1] = UInt8(min(255, Float(out[li + 1]) * inv + cg * A + 0.5))
                    out[li + 2] = UInt8(min(255, Float(out[li + 2]) * inv + cb * A + 0.5))
                    out[li + 3] = UInt8(min(255, Float(out[li + 3]) * inv + 255 * A + 0.5))
                }
            }
        }
        var patches: [TilePatch] = []
        for b in befores {
            patches.append(TilePatch(tx: b.0, ty: b.1, before: b.2, after: layer.readTile(b.0, b.1)))
        }
        return HistoryRecord(id: id, layerID: layer.id, patches: patches)
    }
}
