import SwiftUI
import UIKit

/// 對方的頭像，指著對方筆尖停留的位置（透明度 40%）
final class PeerPointerView: UIView {
    static let avatarSide: CGFloat = 40
    private let imageView = UIImageView()
    private let tail = CAShapeLayer()
    private let nameLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 120, height: 66))
        isUserInteractionEnabled = false
        alpha = 0.4
        let gold = UIColor(red: 0.808, green: 0.659, blue: 0.329, alpha: 1)

        let p = UIBezierPath()
        p.move(to: CGPoint(x: 60 - 7, y: 38))
        p.addLine(to: CGPoint(x: 60 + 7, y: 38))
        p.addLine(to: CGPoint(x: 60, y: 52))
        p.close()
        tail.path = p.cgPath
        tail.fillColor = gold.cgColor
        tail.lineJoin = .round
        tail.strokeColor = gold.cgColor
        tail.lineWidth = 2
        layer.addSublayer(tail)

        imageView.frame = CGRect(x: 60 - PeerPointerView.avatarSide / 2, y: 0,
                                 width: PeerPointerView.avatarSide, height: PeerPointerView.avatarSide)
        imageView.layer.cornerRadius = PeerPointerView.avatarSide / 2
        imageView.clipsToBounds = true
        addSubview(imageView)

        nameLabel.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        nameLabel.textColor = UIColor(red: 0.937, green: 0.890, blue: 0.784, alpha: 1)
        nameLabel.textAlignment = .center
        nameLabel.frame = CGRect(x: 0, y: 53, width: 120, height: 13)
        addSubview(nameLabel)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(peer: PeerInfo?) {
        guard let p = peer else { return }
        imageView.image = AvatarRender.image(avatar: p.avatar, frame: p.frame, side: PeerPointerView.avatarSide)
        nameLabel.text = p.name
    }

    /// 尖端（對應畫布上的位置）在視圖內的座標
    static let tip = CGPoint(x: 60, y: 52)
}

/// 右上角的畫布導航
final class NavigatorView: UIView {
    weak var host: CanvasUIView?
    var thumb: CGImage?
    private let maxSide: CGFloat = 150

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.118, green: 0.090, blue: 0.080, alpha: 0.92)
        layer.cornerRadius = 12
        layer.borderWidth = 1.5
        layer.borderColor = UIColor(red: 0.808, green: 0.659, blue: 0.329, alpha: 1).cgColor
        clipsToBounds = true
        let pan = UIPanGestureRecognizer(target: self, action: #selector(onPan(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: self, action: #selector(onTap(_:)))
        addGestureRecognizer(tap)
        let dbl = UITapGestureRecognizer(target: self, action: #selector(onDouble(_:)))
        dbl.numberOfTapsRequired = 2
        addGestureRecognizer(dbl)
        tap.require(toFail: dbl)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func preferredSize(canvasW: CGFloat, canvasH: CGFloat) -> CGSize {
        let s = maxSide / max(canvasW, canvasH)
        return CGSize(width: max(40, canvasW * s), height: max(40, canvasH * s))
    }

    private var inner: CGRect { bounds.insetBy(dx: 5, dy: 5) }

    private func canvasPoint(from p: CGPoint) -> CGPoint? {
        guard let h = host else { return nil }
        let r = inner
        let cw = CGFloat(h.model.doc.width), ch = CGFloat(h.model.doc.height)
        return CGPoint(x: (p.x - r.minX) / r.width * cw, y: (p.y - r.minY) / r.height * ch)
    }

    @objc private func onPan(_ g: UIPanGestureRecognizer) {
        if let c = canvasPoint(from: g.location(in: self)) { host?.centerOn(canvasPoint: c) }
    }

    @objc private func onTap(_ g: UITapGestureRecognizer) {
        if let c = canvasPoint(from: g.location(in: self)) { host?.centerOn(canvasPoint: c) }
    }

    @objc private func onDouble(_ g: UITapGestureRecognizer) {
        host?.fitToScreen()
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext(), let h = host else { return }
        let r = inner
        c.setFillColor(UIColor(white: 0.93, alpha: 1).cgColor)
        c.fill(r)
        if let t = thumb {
            c.saveGState()
            c.translateBy(x: r.minX, y: r.maxY)
            c.scaleBy(x: 1, y: -1)
            c.interpolationQuality = .medium
            c.draw(t, in: CGRect(x: 0, y: 0, width: r.width, height: r.height))
            c.restoreGState()
        }
        // 目前看到的範圍
        let cw = CGFloat(h.model.doc.width), ch = CGFloat(h.model.doc.height)
        let inv = h.tf.inverted()
        let b = h.bounds
        let corners = [CGPoint(x: 0, y: 0), CGPoint(x: b.width, y: 0), CGPoint(x: b.width, y: b.height), CGPoint(x: 0, y: b.height)]
        let path = UIBezierPath()
        for (i, p) in corners.enumerated() {
            let cp = p.applying(inv)
            let np = CGPoint(x: r.minX + cp.x / cw * r.width, y: r.minY + cp.y / ch * r.height)
            if i == 0 { path.move(to: np) } else { path.addLine(to: np) }
        }
        path.close()
        c.saveGState()
        c.clip(to: r)
        UIColor(red: 0.808, green: 0.659, blue: 0.329, alpha: 0.18).setFill()
        path.fill()
        UIColor(red: 0.62, green: 0.45, blue: 0.14, alpha: 1).setStroke()
        path.lineWidth = 2
        path.lineJoinStyle = .round
        path.stroke()
        c.restoreGState()
    }
}

final class CanvasUIView: UIView, UIGestureRecognizerDelegate {
    let model: CanvasModel
    var tf = CGAffineTransform.identity
    private var didFit = false

    private let navigator = NavigatorView()
    private let pointer = PeerPointerView()
    private var navDirty = true
    private var navTimer: Timer?

    private var strokeTouch: UITouch?
    private var tapStart: CGPoint?
    private var tapTouch: UITouch?

    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
    private lazy var rotate = UIRotationGestureRecognizer(target: self, action: #selector(handleRotate(_:)))
    private lazy var hover = UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:)))

    init(model: CanvasModel) {
        self.model = model
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0.06, green: 0.045, blue: 0.04, alpha: 1)
        isOpaque = true
        clearsContextBeforeDrawing = false
        contentMode = .redraw
        isMultipleTouchEnabled = true

        for g in [pan, pinch, rotate] as [UIGestureRecognizer] {
            g.delegate = self
            g.cancelsTouchesInView = false
            addGestureRecognizer(g)
        }
        pan.allowedScrollTypesMask = [.continuous]
        pan.maximumNumberOfTouches = 2
        addGestureRecognizer(hover)

        navigator.host = self
        addSubview(navigator)
        pointer.isHidden = true
        addSubview(pointer)
        syncInputMode()

        navTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.refreshNavigatorIfNeeded()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { navTimer?.invalidate() }

    var currentScale: CGFloat { (tf.a * tf.a + tf.b * tf.b).squareRoot() }

    // MARK: 版面

    override func layoutSubviews() {
        super.layoutSubviews()
        if !didFit && bounds.width > 10 && bounds.height > 10 {
            didFit = true
            fitToScreen()
        }
        let size = navigator.preferredSize(canvasW: CGFloat(model.doc.width), canvasH: CGFloat(model.doc.height))
        let top = safeAreaInsets.top + 72
        navigator.frame = CGRect(x: bounds.width - size.width - 12 - safeAreaInsets.right, y: top,
                                 width: size.width + 10, height: size.height + 10)
        refreshNavigatorIfNeeded(force: true)
    }

    func fitToScreen() {
        let cw = CGFloat(model.doc.width), ch = CGFloat(model.doc.height)
        let m: CGFloat = 90
        let s = min(max(bounds.width - m * 1.6, 50) / cw, max(bounds.height - m * 1.6, 50) / ch)
        let tx = (bounds.width - cw * s) / 2
        let ty = (bounds.height - ch * s) / 2
        tf = CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: tx, ty: ty)
        viewportChanged()
    }

    func centerOn(canvasPoint c: CGPoint) {
        let m = c.applying(tf)
        let d = CGPoint(x: bounds.midX - m.x, y: bounds.midY - m.y)
        tf = tf.concatenating(CGAffineTransform(translationX: d.x, y: d.y))
        viewportChanged()
    }

    private func viewportChanged() {
        model.viewScale = currentScale
        setNeedsDisplay()
        navigator.setNeedsDisplay()
        updatePeerCursor()
    }

    // MARK: 繪製

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        c.setFillColor(UIColor(red: 0.06, green: 0.045, blue: 0.04, alpha: 1).cgColor)
        c.fill(rect)

        let doc = model.doc
        let cw = CGFloat(doc.width), ch = CGFloat(doc.height)
        let canvasRect = CGRect(x: 0, y: 0, width: cw, height: ch)
        let scale = currentScale
        let inv = tf.inverted()

        c.saveGState()
        c.concatenate(tf)
        c.clip(to: canvasRect)

        // 透明區域的棋盤格
        let vis = rect.applying(inv).intersection(canvasRect)
        if !vis.isNull && !vis.isEmpty {
            c.setFillColor(UIColor(white: 0.93, alpha: 1).cgColor)
            c.fill(vis)
            let sq = max(4, 12 / scale)
            c.setFillColor(UIColor(white: 0.80, alpha: 1).cgColor)
            let i0 = Int((vis.minX / sq).rounded(.down)), i1 = Int((vis.maxX / sq).rounded(.up))
            let j0 = Int((vis.minY / sq).rounded(.down)), j1 = Int((vis.maxY / sq).rounded(.up))
            if i1 >= i0 && j1 >= j0 && (i1 - i0) * (j1 - j0) < 40000 {
                for j in j0...j1 {
                    for i in i0...i1 where (i + j) % 2 == 0 {
                        c.fill(CGRect(x: CGFloat(i) * sq, y: CGFloat(j) * sq, width: sq, height: sq))
                    }
                }
            }
        }

        c.interpolationQuality = scale >= 2 ? .none : .medium
        for l in doc.layers where l.visible {
            guard let img = l.makeImage() else { continue }
            c.saveGState()
            c.setAlpha(CGFloat(l.opacity))
            c.translateBy(x: 0, y: ch)
            c.scaleBy(x: 1, y: -1)
            c.draw(img, in: canvasRect)
            c.restoreGState()
        }
        c.restoreGState()

        // 畫布金邊
        c.saveGState()
        c.concatenate(tf)
        c.setStrokeColor(UIColor(red: 0.808, green: 0.659, blue: 0.329, alpha: 1).cgColor)
        c.setLineWidth(2 / scale)
        c.stroke(canvasRect.insetBy(dx: -1 / scale, dy: -1 / scale))
        c.restoreGState()
    }

    func invalidateCanvas(_ r: CGRect) {
        let vr = r.insetBy(dx: -2, dy: -2).applying(tf).insetBy(dx: -3, dy: -3)
        setNeedsDisplay(vr)
        navDirty = true
    }

    func invalidateAll() {
        setNeedsDisplay()
        navDirty = true
    }

    private func refreshNavigatorIfNeeded(force: Bool = false) {
        if !navDirty && !force { return }
        navDirty = false
        let size = navigator.bounds.size
        let w = max(2, Int(size.width * 2)), h = max(2, Int(size.height * 2))
        navigator.thumb = model.doc.compositeImage(scaledTo: (w, h))
        navigator.setNeedsDisplay()
    }

    // MARK: 對方的游標

    func updatePeerCursor() {
        guard let pc = model.peerCursor, pc.visible, let peer = model.room?.peer else {
            pointer.isHidden = true
            return
        }
        if pointer.superview == nil { addSubview(pointer) }
        pointer.configure(peer: peer)
        let p = CGPoint(x: pc.x, y: pc.y).applying(tf)
        pointer.frame.origin = CGPoint(x: p.x - PeerPointerView.tip.x, y: p.y - PeerPointerView.tip.y)
        pointer.isHidden = false
        bringSubviewToFront(pointer)
    }

    // MARK: 手勢（移動、縮放、旋轉）

    func syncInputMode() {
        // 手指作畫：兩指移動；觸控筆作畫：一指就能移動
        pan.minimumNumberOfTouches = model.inputMode == .finger ? 2 : 1
        pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        return g !== hover && other !== hover
    }

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: self)
        tf = tf.concatenating(CGAffineTransform(translationX: t.x, y: t.y))
        g.setTranslation(.zero, in: self)
        viewportChanged()
    }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        let c = g.location(in: self)
        var s = g.scale
        let cur = currentScale
        if cur * s > 40 { s = 40 / cur }
        if cur * s < 0.03 { s = 0.03 / cur }
        tf = tf.concatenating(CGAffineTransform(translationX: -c.x, y: -c.y))
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: c.x, y: c.y))
        g.scale = 1
        viewportChanged()
    }

    @objc private func handleRotate(_ g: UIRotationGestureRecognizer) {
        let c = g.location(in: self)
        tf = tf.concatenating(CGAffineTransform(translationX: -c.x, y: -c.y))
            .concatenating(CGAffineTransform(rotationAngle: g.rotation))
            .concatenating(CGAffineTransform(translationX: c.x, y: c.y))
        g.rotation = 0
        viewportChanged()
    }

    @objc private func handleHover(_ g: UIHoverGestureRecognizer) {
        switch g.state {
        case .began, .changed:
            model.sendCursor(g.location(in: self).applying(tf.inverted()))
        case .ended, .cancelled:
            model.sendCursor(nil)
        default:
            break
        }
    }

    // MARK: 觸控作畫

    private func canDraw(_ t: UITouch) -> Bool {
        if model.inputMode == .pencil { return t.type == .pencil }
        return t.type != .pencil
    }

    private func pressure(of t: UITouch) -> Float {
        if t.maximumPossibleForce > 0 {
            let p = Float(t.force / t.maximumPossibleForce)
            return min(1, max(0.02, powf(p, 0.8) * 1.15))
        }
        return 1
    }

    private func canvasPoint(_ t: UITouch) -> CGPoint {
        t.location(in: self).applying(tf.inverted())
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if strokeTouch != nil || tapTouch != nil {
            // 手指作畫時，第二根手指落下代表要移動畫面：取消這一筆
            if model.inputMode == .finger {
                cancelDrawing()
            }
            return
        }
        for t in touches where canDraw(t) {
            if model.inputMode == .finger && (event?.allTouches?.count ?? 1) > 1 { continue }
            if model.tool == .bucket {
                tapTouch = t
                tapStart = t.location(in: self)
            } else {
                strokeTouch = t
                let p = canvasPoint(t)
                model.strokeBegin(at: p, pressure: pressure(of: t))
                model.sendCursor(p)
            }
            break
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let st = strokeTouch, touches.contains(st) {
            let list = event?.coalescedTouches(for: st) ?? [st]
            var samples: [(CGPoint, Float)] = []
            let inv = tf.inverted()
            for t in list {
                samples.append((t.location(in: self).applying(inv), pressure(of: t)))
            }
            model.strokeMove(samples)
            model.sendCursor(canvasPoint(st))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let st = strokeTouch, touches.contains(st) {
            model.strokeEnd()
            strokeTouch = nil
            model.scheduleCursorHide()
        }
        if let tt = tapTouch, touches.contains(tt) {
            let p = tt.location(in: self)
            if let s = tapStart, hypot(p.x - s.x, p.y - s.y) < 12 {
                model.fillTap(at: canvasPoint(tt))
            }
            tapTouch = nil
            tapStart = nil
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let st = strokeTouch, touches.contains(st) {
            model.strokeCancel()
            strokeTouch = nil
        }
        if let tt = tapTouch, touches.contains(tt) {
            tapTouch = nil
            tapStart = nil
        }
    }

    private func cancelDrawing() {
        if strokeTouch != nil {
            model.strokeCancel()
            strokeTouch = nil
        }
        tapTouch = nil
        tapStart = nil
    }
}

struct CanvasRepresentable: UIViewRepresentable {
    let model: CanvasModel

    func makeUIView(context: Context) -> CanvasUIView {
        let v = CanvasUIView(model: model)
        model.canvasView = v
        return v
    }

    func updateUIView(_ uiView: CanvasUIView, context: Context) {
        uiView.syncInputMode()
    }
}
