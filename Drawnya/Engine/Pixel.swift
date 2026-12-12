import UIKit
import CoreGraphics

let kTile = 64

struct IRect {
    var x0: Int
    var y0: Int
    var x1: Int   // 含
    var y1: Int   // 含
}

final class Layer {
    let id: String
    var name: String
    var visible: Bool = true
    var opacity: Float = 1
    let width: Int
    let height: Int
    let ctx: CGContext
    let data: UnsafeMutablePointer<UInt8>

    var byteCount: Int { width * height * 4 }

    init(id: String = UUID().uuidString, name: String, width: Int, height: Int) {
        self.id = id
        self.name = name
        self.width = width
        self.height = height
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                          bytesPerRow: width * 4, space: cs,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        self.ctx = c
        self.data = c.data!.assumingMemoryBound(to: UInt8.self)
        memset(self.data, 0, width * height * 4)
    }

    func fillOpaque(r: UInt8, g: UInt8, b: UInt8) {
        var i = 0
        let n = width * height
        while i < n {
            let p = i * 4
            data[p] = r; data[p + 1] = g; data[p + 2] = b; data[p + 3] = 255
            i += 1
        }
    }

    func clear() { memset(data, 0, byteCount) }

    func copyPixels(from other: Layer) {
        if other.width == width && other.height == height {
            memcpy(data, other.data, byteCount)
        }
    }

    func makeImage() -> CGImage? { ctx.makeImage() }

    func pngData() -> Data? {
        guard let img = ctx.makeImage() else { return nil }
        return UIImage(cgImage: img).pngData()
    }

    @discardableResult
    func load(png: Data) -> Bool {
        guard let ui = UIImage(data: png), let cg = ui.cgImage else { return false }
        ctx.saveGState()
        ctx.setBlendMode(.copy)
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        ctx.restoreGState()
        return true
    }

    func thumbnail(maxSide: Int) -> UIImage? {
        let scale = Double(maxSide) / Double(max(width, height))
        let tw = max(1, Int(Double(width) * scale))
        let th = max(1, Int(Double(height) * scale))
        guard let img = ctx.makeImage() else { return nil }
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let c = CGContext(data: nil, width: tw, height: th, bitsPerComponent: 8, bytesPerRow: 0,
                                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .medium
        c.draw(img, in: CGRect(x: 0, y: 0, width: tw, height: th))
        guard let out = c.makeImage() else { return nil }
        return UIImage(cgImage: out)
    }

    // 區塊讀寫（復原／重做用）
    func tileDims(_ tx: Int, _ ty: Int) -> (w: Int, h: Int) {
        let x0 = tx * kTile
        let y0 = ty * kTile
        return (max(0, min(kTile, width - x0)), max(0, min(kTile, height - y0)))
    }

    func readTile(_ tx: Int, _ ty: Int) -> [UInt8] {
        let d = tileDims(tx, ty)
        var out = [UInt8](repeating: 0, count: d.w * d.h * 4)
        if d.w == 0 || d.h == 0 { return out }
        let x0 = tx * kTile
        let y0 = ty * kTile
        out.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            for row in 0..<d.h {
                memcpy(base + row * d.w * 4, data + ((y0 + row) * width + x0) * 4, d.w * 4)
            }
        }
        return out
    }

    func writeTile(_ tx: Int, _ ty: Int, bytes: [UInt8]) {
        let d = tileDims(tx, ty)
        if d.w == 0 || d.h == 0 || bytes.count < d.w * d.h * 4 { return }
        let x0 = tx * kTile
        let y0 = ty * kTile
        bytes.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            for row in 0..<d.h {
                memcpy(data + ((y0 + row) * width + x0) * 4, base + row * d.w * 4, d.w * 4)
            }
        }
    }
}

struct LayerSnapshot: Codable {
    var id: String
    var name: String
    var visible: Bool
    var opacity: Float
    var png: Data
}

struct DocSnapshot: Codable {
    var width: Int
    var height: Int
    var layers: [LayerSnapshot]
    var activeID: String
}

final class Doc {
    let width: Int
    let height: Int
    var layers: [Layer] = []
    var activeID: String = ""

    init(width: Int, height: Int, withDefaults: Bool) {
        self.width = width
        self.height = height
        if withDefaults {
            let bg = Layer(name: "背景", width: width, height: height)
            bg.fillOpaque(r: 255, g: 255, b: 255)
            let first = Layer(name: "圖層 1", width: width, height: height)
            layers = [bg, first]
            activeID = first.id
        }
    }

    convenience init?(snapshot: DocSnapshot) {
        guard snapshot.width > 0, snapshot.height > 0, snapshot.width <= 8192, snapshot.height <= 8192 else { return nil }
        self.init(width: snapshot.width, height: snapshot.height, withDefaults: false)
        for s in snapshot.layers {
            let l = Layer(id: s.id, name: s.name, width: width, height: height)
            l.visible = s.visible
            l.opacity = s.opacity
            l.load(png: s.png)
            layers.append(l)
        }
        activeID = snapshot.activeID
        if layer(activeID) == nil { activeID = layers.last?.id ?? "" }
    }

    func snapshot() -> DocSnapshot {
        let ls = layers.map { LayerSnapshot(id: $0.id, name: $0.name, visible: $0.visible, opacity: $0.opacity, png: $0.pngData() ?? Data()) }
        return DocSnapshot(width: width, height: height, layers: ls, activeID: activeID)
    }

    func layer(_ id: String) -> Layer? { layers.first { $0.id == id } }
    func index(of id: String) -> Int? { layers.firstIndex { $0.id == id } }
    var active: Layer? { layer(activeID) }

    /// 合成可見圖層（輸出尺寸可縮小）
    func compositeImage(scaledTo size: (w: Int, h: Int)? = nil) -> CGImage? {
        let tw = size?.w ?? width
        let th = size?.h ?? height
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let c = CGContext(data: nil, width: tw, height: th, bitsPerComponent: 8, bytesPerRow: 0,
                                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        for l in layers where l.visible {
            guard let img = l.makeImage() else { continue }
            c.setAlpha(CGFloat(l.opacity))
            c.draw(img, in: CGRect(x: 0, y: 0, width: tw, height: th))
        }
        return c.makeImage()
    }

    /// 取得畫面上某一點合成後的顏色（吸色器用）；完全透明回傳 nil
    func sample(x: Int, y: Int) -> RGB8? {
        guard x >= 0, y >= 0, x < width, y < height else { return nil }
        var r: Float = 0, g: Float = 0, b: Float = 0, a: Float = 0
        for l in layers where l.visible {
            let i = (y * width + x) * 4
            let o = l.opacity
            let sr = Float(l.data[i]) / 255 * o
            let sg = Float(l.data[i + 1]) / 255 * o
            let sb = Float(l.data[i + 2]) / 255 * o
            let sa = Float(l.data[i + 3]) / 255 * o
            r = sr + r * (1 - sa)
            g = sg + g * (1 - sa)
            b = sb + b * (1 - sa)
            a = sa + a * (1 - sa)
        }
        if a <= 0.001 { return nil }
        func ch(_ v: Float) -> UInt8 { UInt8(min(255, max(0, (v / a * 255).rounded()))) }
        return RGB8(r: ch(r), g: ch(g), b: ch(b))
    }

    /// 合成後的像素（預乘 RGBA），油漆桶取樣「全部圖層」時使用
    func compositeBuffer() -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: width * height * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        buf.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let c = CGContext(data: base, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: cs,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            for l in layers where l.visible {
                guard let img = l.makeImage() else { continue }
                c.setAlpha(CGFloat(l.opacity))
                c.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        return buf
    }
}
