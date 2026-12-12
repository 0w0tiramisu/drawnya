import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension UTType {
    /// Drawnya 畫布檔（.nya）：內含所有圖層與畫布資訊
    static let nya = UTType(exportedAs: "com.drawnya.nya", conformingTo: .data)
}

struct CanvasMeta: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var width: Int
    var height: Int
    var created: Date
    var modified: Date
}

/// .nya 的內容：JSON，圖層以 PNG 存放
struct NyaFile: Codable {
    var format: String
    var version: Int
    var meta: CanvasMeta
    var doc: DocSnapshot
}

private struct SaveLayer {
    var id: String
    var name: String
    var visible: Bool
    var opacity: Float
    var image: CGImage?
}

final class CanvasStore: ObservableObject {
    @Published private(set) var items: [CanvasMeta] = []

    let dir: URL
    private let thumbCache = NSCache<NSString, UIImage>()
    private let ioQueue = DispatchQueue(label: "drawnya.store", qos: .userInitiated)

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("Drawnya", isDirectory: true).appendingPathComponent("Canvases", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        loadIndex()
    }

    private var indexURL: URL { dir.appendingPathComponent("index.json") }
    func fileURL(_ id: String) -> URL { dir.appendingPathComponent(id + ".nya") }
    private func thumbURL(_ id: String) -> URL { dir.appendingPathComponent(id + ".png") }

    private func loadIndex() {
        guard let d = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([CanvasMeta].self, from: d) else { return }
        items = list
            .filter { FileManager.default.fileExists(atPath: fileURL($0.id).path) }
            .sorted { $0.modified > $1.modified }
    }

    private func saveIndex() {
        if let d = try? JSONEncoder().encode(items) { try? d.write(to: indexURL, options: .atomic) }
    }

    private func upsert(_ m: CanvasMeta) {
        if let i = items.firstIndex(where: { $0.id == m.id }) { items[i] = m } else { items.append(m) }
        items.sort { $0.modified > $1.modified }
        saveIndex()
    }

    func nextName(prefix: String = "畫布") -> String {
        var n = items.count + 1
        while items.contains(where: { $0.name == "\(prefix) \(n)" }) { n += 1 }
        return "\(prefix) \(n)"
    }

    func makeMeta(width: Int, height: Int, name: String) -> CanvasMeta {
        let now = Date()
        return CanvasMeta(id: UUID().uuidString, name: name, width: width, height: height, created: now, modified: now)
    }

    // MARK: 儲存

    func save(doc: Doc, meta: CanvasMeta, completion: (() -> Void)? = nil) {
        var m = meta
        m.modified = Date()
        var layers: [SaveLayer] = []
        for l in doc.layers {
            layers.append(SaveLayer(id: l.id, name: l.name, visible: l.visible, opacity: l.opacity, image: l.makeImage()))
        }
        let w = doc.width, h = doc.height, aid = doc.activeID
        let sc = 360.0 / Double(max(w, h))
        let thumb = doc.compositeImage(scaledTo: (max(1, Int(Double(w) * sc)), max(1, Int(Double(h) * sc))))

        ioQueue.async { [weak self] in
            guard let self = self else { return }
            var ls: [LayerSnapshot] = []
            for l in layers {
                var png = Data()
                if let img = l.image, let d = UIImage(cgImage: img).pngData() { png = d }
                ls.append(LayerSnapshot(id: l.id, name: l.name, visible: l.visible, opacity: l.opacity, png: png))
            }
            let file = NyaFile(format: "nya", version: 1, meta: m,
                               doc: DocSnapshot(width: w, height: h, layers: ls, activeID: aid))
            if let data = try? JSONEncoder().encode(file) {
                try? data.write(to: self.fileURL(m.id), options: .atomic)
            }
            if let t = thumb, let png = UIImage(cgImage: t).pngData() {
                try? png.write(to: self.thumbURL(m.id), options: .atomic)
            }
            DispatchQueue.main.async {
                self.thumbCache.removeObject(forKey: m.id as NSString)
                self.upsert(m)
                completion?()
            }
        }
    }

    // MARK: 讀取

    func load(id: String, completion: @escaping (Doc?, CanvasMeta?) -> Void) {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            var doc: Doc? = nil
            var fileMeta: CanvasMeta? = nil
            if let data = try? Data(contentsOf: self.fileURL(id)),
               let f = try? JSONDecoder().decode(NyaFile.self, from: data) {
                doc = Doc(snapshot: f.doc)
                fileMeta = f.meta
            }
            DispatchQueue.main.async {
                let m = self.items.first(where: { $0.id == id }) ?? fileMeta
                completion(doc, m)
            }
        }
    }

    func thumbnail(_ id: String) -> UIImage? {
        if let c = thumbCache.object(forKey: id as NSString) { return c }
        guard let d = try? Data(contentsOf: thumbURL(id)), let img = UIImage(data: d) else { return nil }
        thumbCache.setObject(img, forKey: id as NSString)
        return img
    }

    // MARK: 管理

    func delete(_ id: String) {
        try? FileManager.default.removeItem(at: fileURL(id))
        try? FileManager.default.removeItem(at: thumbURL(id))
        thumbCache.removeObject(forKey: id as NSString)
        items.removeAll { $0.id == id }
        saveIndex()
    }

    func rename(_ id: String, to name: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        if n.isEmpty { return }
        items[i].name = n
        saveIndex()
    }

    /// 匯入 .nya：給它新的代號，避免和現有畫布衝突
    func importData(_ data: Data, completion: @escaping (Bool) -> Void) {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            guard let f = try? JSONDecoder().decode(NyaFile.self, from: data), f.format == "nya",
                  let doc = Doc(snapshot: f.doc) else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            var m = f.meta
            m.id = UUID().uuidString
            m.modified = Date()
            let file = NyaFile(format: "nya", version: f.version, meta: m, doc: f.doc)
            let ok = (try? JSONEncoder().encode(file)).flatMap { try? $0.write(to: self.fileURL(m.id), options: .atomic) } != nil
            let sc = 360.0 / Double(max(doc.width, doc.height))
            if let t = doc.compositeImage(scaledTo: (max(1, Int(Double(doc.width) * sc)), max(1, Int(Double(doc.height) * sc)))),
               let png = UIImage(cgImage: t).pngData() {
                try? png.write(to: self.thumbURL(m.id), options: .atomic)
            }
            DispatchQueue.main.async {
                if ok { self.upsert(m) }
                completion(ok)
            }
        }
    }
}
