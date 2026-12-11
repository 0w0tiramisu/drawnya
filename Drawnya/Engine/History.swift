import Foundation

struct TilePatch {
    var tx: Int
    var ty: Int
    var before: [UInt8]
    var after: [UInt8]
}

final class HistoryRecord {
    let id: String
    let layerID: String
    var patches: [TilePatch]

    init(id: String, layerID: String, patches: [TilePatch]) {
        self.id = id
        self.layerID = layerID
        self.patches = patches
    }

    /// 回傳被改動的像素範圍
    @discardableResult
    func apply(to layer: Layer, useAfter: Bool) -> IRect? {
        var rect: IRect? = nil
        for p in patches {
            layer.writeTile(p.tx, p.ty, bytes: useAfter ? p.after : p.before)
            let d = layer.tileDims(p.tx, p.ty)
            let r = IRect(x0: p.tx * kTile, y0: p.ty * kTile, x1: p.tx * kTile + d.w - 1, y1: p.ty * kTile + d.h - 1)
            if var cur = rect {
                cur.x0 = min(cur.x0, r.x0); cur.y0 = min(cur.y0, r.y0)
                cur.x1 = max(cur.x1, r.x1); cur.y1 = max(cur.y1, r.y1)
                rect = cur
            } else {
                rect = r
            }
        }
        return rect
    }
}
