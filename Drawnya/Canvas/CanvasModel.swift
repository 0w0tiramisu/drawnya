import SwiftUI
import UIKit

enum Tool: String {
    case brush, eraser, bucket
}

enum InputMode: String {
    case finger, pencil
}

struct FillSettings: Equatable {
    var tolerance: Double = 20     // 百分比
    var gap: Double = 0            // 封閉間隙（像素）
    var opacity: Double = 100      // 百分比
    var sampleAll: Bool = false    // 取樣全部圖層
}

struct PeerCursor {
    var x: CGFloat
    var y: CGFloat
    var visible: Bool
}

private struct LayerMeta {
    var id: String
    var name: String
    var visible: Bool
    var opacity: Float
    var image: CGImage?
}

final class CanvasModel: ObservableObject {
    let doc: Doc
    let room: Room?

    @Published var tool: Tool = .brush
    @Published var brush = BrushSettings()
    @Published var eraser = BrushSettings(kind: .pen, size: 24, opacity: 1, smoothing: true,
                                          smoothStrength: 0.5, antialias: true, pressure: true)
    @Published var fill = FillSettings()
    @Published var inputMode: InputMode {
        didSet { UserDefaults.standard.set(inputMode.rawValue, forKey: "drawnya.input") }
    }
    @Published var color1 = RGB8.black
    @Published var color2 = RGB8.white
    @Published var slot: ColorSlot = .first
    @Published var activeID: String
    @Published var layerRevision = 0
    @Published var thumbTick = 0
    @Published var canUndo = false
    @Published var canRedo = false
    @Published var busy = false
    @Published var toast: String? = nil

    var viewScale: CGFloat = 1
    var peerCursor: PeerCursor? = nil
    weak var canvasView: CanvasUIView?

    // 本機筆劃
    private var localSession: StrokeSession?
    private var activeSettings = BrushSettings()
    private var smoothPos = CGPoint.zero
    private var lastRaw = CGPoint.zero
    private var smoothP: Float = 1
    private var pendingPts: [Float] = []
    private var flushTimer: Timer?
    private var remoteSessions: [String: StrokeSession] = [:]

    // 復原
    private var records: [String: HistoryRecord] = [:]
    private var myUndo: [String] = []
    private var myRedo: [String] = []
    private var peerOrder: [String] = []

    // 連線同步
    private var syncing = false
    private var deferred: [Msg] = []
    private var lastCursorSent: TimeInterval = 0
    private var cursorHideWork: DispatchWorkItem?
    private var lastPropsSent: TimeInterval = 0

    init(doc: Doc, room: Room?) {
        self.doc = doc
        self.room = room
        self.activeID = doc.activeID
        let saved = UserDefaults.standard.string(forKey: "drawnya.input") ?? ""
        self.inputMode = InputMode(rawValue: saved) ?? .pencil
        if let r = room {
            r.onMessage = { [weak self] m in self?.handle(m) }
            r.onPeerReady = { [weak self] in self?.sendSync() }
            r.onPeerGone = { [weak self] in
                self?.peerCursor = nil
                self?.canvasView?.updatePeerCursor()
                self?.showToast("對方已離開")
            }
        }
    }

    // MARK: 顏色

    var currentColor: RGB8 { slot == .second ? color2 : color1 }

    func colorBinding() -> Binding<RGB8> {
        Binding<RGB8>(
            get: { [weak self] in
                guard let s = self else { return .black }
                return s.slot == .second ? s.color2 : s.color1
            },
            set: { [weak self] v in
                guard let s = self else { return }
                if s.slot == .first { s.color1 = v } else if s.slot == .second { s.color2 = v }
            }
        )
    }

    func showToast(_ t: String) {
        toast = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.toast == t { self?.toast = nil }
        }
    }

    // MARK: 送出

    private func emit(_ m: Msg) {
        guard let r = room else { return }
        if syncing { deferred.append(m) } else { r.send(m) }
    }

    func sendSync() {
        syncing = true
        var metas: [LayerMeta] = []
        for l in doc.layers {
            metas.append(LayerMeta(id: l.id, name: l.name, visible: l.visible, opacity: l.opacity, image: l.makeImage()))
        }
        let w = doc.width, h = doc.height, aid = doc.activeID
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var ls: [LayerSnapshot] = []
            for m in metas {
                var png = Data()
                if let img = m.image, let d = UIImage(cgImage: img).pngData() { png = d }
                ls.append(LayerSnapshot(id: m.id, name: m.name, visible: m.visible, opacity: m.opacity, png: png))
            }
            let snap = DocSnapshot(width: w, height: h, layers: ls, activeID: aid)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.room?.send(.sync(snap))
                self.syncing = false
                for m in self.deferred { self.room?.send(m) }
                self.deferred.removeAll()
            }
        }
    }

    // MARK: 本機筆劃

    func strokeBegin(at p: CGPoint, pressure: Float) {
        guard localSession == nil, let layer = doc.active else { return }
        let s = tool == .eraser ? eraser : brush
        let erase = (tool == .eraser) || slot == .clear
        let col = currentColor
        let header = StrokeHeader(id: UUID().uuidString, layerID: layer.id, kind: s.kind,
                                  size: Float(s.size), opacity: Float(s.opacity),
                                  r: col.r, g: col.g, b: col.b, erase: erase, aa: s.antialias)
        activeSettings = s
        localSession = StrokeSession(header: header, layer: layer)
        emit(.strokeBegin(header))
        smoothPos = p
        lastRaw = p
        smoothP = pressure
        addLocalPoint(p, pressure)
        startFlushTimer()
    }

    func strokeMove(_ samples: [(CGPoint, Float)]) {
        guard localSession != nil else { return }
        let s = activeSettings
        for (pt, pr) in samples {
            lastRaw = pt
            var target = pt
            var pp = pr
            if s.smoothing {
                let R = CGFloat(s.smoothStrength) * 34 / max(viewScale, 0.01)
                let dx = pt.x - smoothPos.x
                let dy = pt.y - smoothPos.y
                let d = (dx * dx + dy * dy).squareRoot()
                if d <= R { continue }
                let k = (d - R) / d
                smoothPos = CGPoint(x: smoothPos.x + dx * k, y: smoothPos.y + dy * k)
                target = smoothPos
                smoothP = smoothP * 0.6 + pr * 0.4
                pp = smoothP
            } else {
                smoothPos = pt
            }
            addLocalPoint(target, pp)
        }
    }

    private func addLocalPoint(_ p: CGPoint, _ pressure: Float) {
        let pp = activeSettings.pressure ? pressure : 1
        let flat: [Float] = [Float(p.x), Float(p.y), pp]
        if let r = localSession?.add(flat) { invalidate(r) }
        pendingPts += flat
    }

    func strokeEnd() {
        guard let session = localSession else { return }
        if activeSettings.smoothing && (lastRaw.x != smoothPos.x || lastRaw.y != smoothPos.y) {
            addLocalPoint(lastRaw, smoothP)
        }
        flushPending()
        flushTimer?.invalidate()
        flushTimer = nil
        let rec = session.finish()
        emit(.strokeEnd(id: session.header.id))
        localSession = nil
        if let rec = rec { register(rec, mine: true) }
        thumbTick += 1
    }

    /// 觸控被兩指手勢接手時，把這一筆復原
    func strokeCancel() {
        guard let session = localSession else { return }
        flushPending()
        flushTimer?.invalidate()
        flushTimer = nil
        let rec = session.finish()
        emit(.strokeEnd(id: session.header.id))
        localSession = nil
        if let rec = rec {
            records[rec.id] = rec
            if let layer = doc.layer(rec.layerID), let r = rec.apply(to: layer, useAfter: false) {
                invalidate(CGRect(x: r.x0, y: r.y0, width: r.x1 - r.x0 + 1, height: r.y1 - r.y0 + 1))
            }
            emit(.undo(id: rec.id))
            records[rec.id] = nil
        }
    }

    var isStroking: Bool { localSession != nil }

    private func startFlushTimer() {
        flushTimer?.invalidate()
        flushTimer = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] _ in
            self?.flushPending()
        }
    }

    private func flushPending() {
        guard let s = localSession, !pendingPts.isEmpty else { return }
        emit(.strokePoints(id: s.header.id, pts: pendingPts))
        pendingPts.removeAll(keepingCapacity: true)
    }

    // MARK: 油漆桶

    func fillTap(at p: CGPoint) {
        guard let layer = doc.active, !busy else { return }
        let x = Int(p.x.rounded(.down)), y = Int(p.y.rounded(.down))
        if x < 0 || y < 0 || x >= doc.width || y >= doc.height { return }
        let col = currentColor
        let params = FillParams(layerID: layer.id, x: x, y: y,
                                tolerance: Float(fill.tolerance / 100), gap: Int(fill.gap),
                                opacity: Float(fill.opacity / 100), r: col.r, g: col.g, b: col.b,
                                erase: slot == .clear, sampleAll: fill.sampleAll)
        let id = UUID().uuidString
        runFill(id: id, params: params, mine: true)
        emit(.fill(id: id, params: params))
    }

    private func runFill(id: String, params: FillParams, mine: Bool) {
        guard let layer = doc.layer(params.layerID) else { return }
        let src: [UInt8]
        if params.sampleAll {
            src = doc.compositeBuffer()
        } else {
            src = Array(UnsafeBufferPointer(start: layer.data, count: layer.byteCount))
        }
        let w = doc.width, h = doc.height
        busy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = FillEngine.computeMask(src: src, w: w, h: h, x: params.x, y: params.y,
                                             tolerance: params.tolerance, gap: params.gap)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.busy = false
                guard let res = res, let layer = self.doc.layer(params.layerID) else { return }
                let rec = FillEngine.apply(res, to: layer, id: id, params: params)
                self.register(rec, mine: mine)
                self.invalidate(CGRect(x: res.rect.x0, y: res.rect.y0,
                                       width: res.rect.x1 - res.rect.x0 + 1, height: res.rect.y1 - res.rect.y0 + 1))
                self.thumbTick += 1
            }
        }
    }

    // MARK: 復原／重做

    private func register(_ rec: HistoryRecord, mine: Bool) {
        records[rec.id] = rec
        if mine {
            myUndo.append(rec.id)
            for id in myRedo { records[id] = nil }
            myRedo.removeAll()
            while myUndo.count > 40 {
                let old = myUndo.removeFirst()
                records[old] = nil
            }
        } else {
            peerOrder.append(rec.id)
            while peerOrder.count > 40 {
                let old = peerOrder.removeFirst()
                records[old] = nil
            }
        }
        updateFlags()
    }

    private func updateFlags() {
        canUndo = !myUndo.isEmpty
        canRedo = !myRedo.isEmpty
    }

    func undo() {
        guard localSession == nil, let id = myUndo.popLast() else { return }
        applyHistory(id, useAfter: false)
        myRedo.append(id)
        emit(.undo(id: id))
        updateFlags()
    }

    func redo() {
        guard localSession == nil, let id = myRedo.popLast() else { return }
        applyHistory(id, useAfter: true)
        myUndo.append(id)
        emit(.redo(id: id))
        updateFlags()
    }

    private func applyHistory(_ id: String, useAfter: Bool) {
        guard let rec = records[id], let layer = doc.layer(rec.layerID) else { return }
        if let r = rec.apply(to: layer, useAfter: useAfter) {
            invalidate(CGRect(x: r.x0, y: r.y0, width: r.x1 - r.x0 + 1, height: r.y1 - r.y0 + 1))
        }
        thumbTick += 1
    }

    // MARK: 圖層

    func setActive(_ id: String) {
        if doc.layer(id) != nil { activeID = id; doc.activeID = id }
    }

    func addLayer() {
        let n = doc.layers.count + 1
        let id = UUID().uuidString
        let name = "圖層 \(n)"
        let idx = (doc.index(of: activeID) ?? (doc.layers.count - 1)) + 1
        insertLayer(id: id, name: name, index: idx)
        setActive(id)
        emit(.layerAdd(id: id, name: name, index: idx))
    }

    private func insertLayer(id: String, name: String, index: Int) {
        let l = Layer(id: id, name: name, width: doc.width, height: doc.height)
        doc.layers.insert(l, at: min(max(index, 0), doc.layers.count))
        layersChanged()
    }

    func duplicateLayer(_ id: String) {
        guard let src = doc.layer(id) else { return }
        let newID = UUID().uuidString
        copyLayer(src: src, newID: newID)
        setActive(newID)
        emit(.layerDuplicate(src: id, id: newID))
    }

    private func copyLayer(src: Layer, newID: String) {
        let l = Layer(id: newID, name: src.name + " 副本", width: doc.width, height: doc.height)
        l.copyPixels(from: src)
        l.visible = src.visible
        l.opacity = src.opacity
        let idx = (doc.index(of: src.id) ?? doc.layers.count - 1) + 1
        doc.layers.insert(l, at: idx)
        layersChanged()
    }

    func deleteLayer(_ id: String) {
        guard doc.layers.count > 1 else { showToast("至少要保留一個圖層"); return }
        removeLayer(id)
        emit(.layerDelete(id: id))
    }

    private func removeLayer(_ id: String) {
        guard let i = doc.index(of: id) else { return }
        doc.layers.remove(at: i)
        if activeID == id {
            let j = min(i, doc.layers.count - 1)
            setActive(doc.layers[j].id)
        }
        layersChanged()
    }

    func moveLayer(_ id: String, by d: Int) {
        guard let i = doc.index(of: id) else { return }
        let j = i + d
        if j < 0 || j >= doc.layers.count { return }
        reorder(id, to: j)
        emit(.layerMove(id: id, index: j))
    }

    private func reorder(_ id: String, to j: Int) {
        guard let i = doc.index(of: id) else { return }
        let l = doc.layers.remove(at: i)
        doc.layers.insert(l, at: min(max(j, 0), doc.layers.count))
        layersChanged()
    }

    func updateLayer(_ id: String, name: String? = nil, visible: Bool? = nil, opacity: Float? = nil) {
        guard let l = doc.layer(id) else { return }
        if let n = name { l.name = n }
        if let v = visible { l.visible = v }
        if let o = opacity { l.opacity = min(max(o, 0), 1) }
        layersChanged()
        let now = Date.timeIntervalSinceReferenceDate
        if name != nil || visible != nil || now - lastPropsSent > 0.1 {
            lastPropsSent = now
            emit(.layerProps(id: id, name: l.name, visible: l.visible, opacity: l.opacity))
        }
    }

    /// 拖曳不透明度結束時補送最後的值
    func commitLayerProps(_ id: String) {
        guard let l = doc.layer(id) else { return }
        emit(.layerProps(id: id, name: l.name, visible: l.visible, opacity: l.opacity))
    }

    private func layersChanged() {
        layerRevision += 1
        canvasView?.invalidateAll()
    }

    // MARK: 游標

    func sendCursor(_ p: CGPoint?) {
        guard room != nil else { return }
        let now = Date.timeIntervalSinceReferenceDate
        cursorHideWork?.cancel()
        guard let p = p else {
            emit(.cursor(x: 0, y: 0, visible: false))
            return
        }
        if now - lastCursorSent > 0.033 {
            lastCursorSent = now
            emit(.cursor(x: Float(p.x), y: Float(p.y), visible: true))
        }
    }

    /// 手指或筆離開後，過一會兒再讓對方那邊的游標消失
    func scheduleCursorHide() {
        cursorHideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.emit(.cursor(x: 0, y: 0, visible: false)) }
        cursorHideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: w)
    }

    // MARK: 顯示

    func invalidate(_ r: CGRect) {
        canvasView?.invalidateCanvas(r)
    }

    // MARK: 收到對方的訊息

    private func handle(_ m: Msg) {
        switch m {
        case .strokeBegin(let h):
            if let layer = doc.layer(h.layerID) { remoteSessions[h.id] = StrokeSession(header: h, layer: layer) }
        case .strokePoints(let id, let pts):
            if let s = remoteSessions[id], let r = s.add(pts) { invalidate(r) }
        case .strokeEnd(let id):
            if let s = remoteSessions.removeValue(forKey: id), let rec = s.finish() { register(rec, mine: false) }
            thumbTick += 1
        case .fill(let id, let p):
            runFill(id: id, params: p, mine: false)
        case .undo(let id):
            applyHistory(id, useAfter: false)
        case .redo(let id):
            applyHistory(id, useAfter: true)
        case .layerAdd(let id, let name, let index):
            if doc.layer(id) == nil { insertLayer(id: id, name: name, index: index) }
        case .layerDelete(let id):
            if doc.layers.count > 1 { removeLayer(id) }
        case .layerDuplicate(let src, let id):
            if let l = doc.layer(src), doc.layer(id) == nil { copyLayer(src: l, newID: id) }
        case .layerMove(let id, let index):
            reorder(id, to: index)
        case .layerProps(let id, let name, let visible, let opacity):
            if let l = doc.layer(id) {
                l.name = name
                l.visible = visible
                l.opacity = opacity
                layersChanged()
            }
        case .cursor(let x, let y, let visible):
            peerCursor = PeerCursor(x: CGFloat(x), y: CGFloat(y), visible: visible)
            canvasView?.updatePeerCursor()
        default:
            break
        }
    }

    // MARK: 匯出

    func exportImage() -> UIImage? {
        guard let cg = doc.compositeImage() else { return nil }
        return UIImage(cgImage: cg)
    }

    func shutdown() {
        flushTimer?.invalidate()
        room?.stop()
    }
}
