import Foundation
import MultipeerConnectivity
import Network

enum WireState: Equatable {
    case waiting          // 房主：等待大家加入
    case searching        // 加入者：尋找房間
    case connecting
    case connected
    case closed
    case failed(String)
}

/// 一條「線路」可以連到多位成員。
/// 房主可同時連多條（每位加入者一條），加入者只有一條（代號固定為 "host"）。
protocol Wire: AnyObject {
    var onState: ((WireState) -> Void)? { get set }
    var onLinkUp: ((String) -> Void)? { get set }
    var onLinkDown: ((String) -> Void)? { get set }
    var onData: ((String, Data) -> Void)? { get set }
    func start()
    /// link 為 nil 代表送給目前所有連線
    func send(_ data: Data, to link: String?)
    func drop(_ link: String)
    func stop()
}

let kWireMaxLinks = 6

// MARK: - 藍芽／近距離（MultipeerConnectivity）

final class MCWire: NSObject, Wire, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    var onState: ((WireState) -> Void)?
    var onLinkUp: ((String) -> Void)?
    var onLinkDown: ((String) -> Void)?
    var onData: ((String, Data) -> Void)?

    private struct Link {
        let peer: MCPeerID
        let session: MCSession
    }

    private let isHost: Bool
    private let tag: String
    private let myPeer = MCPeerID(displayName: "dn-" + String(UUID().uuidString.prefix(8)))
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var stopped = false

    // 房主：每位加入者各用一個 session，才能單獨踢掉某一位
    private var hostSessions: [MCSession] = []
    private var links: [String: Link] = [:]

    // 加入者
    private var guestSession: MCSession?
    private var hostPeer: MCPeerID?

    init(code: String, host: Bool) {
        self.isHost = host
        self.tag = codeTag(code)
        super.init()
        if !host {
            let s = MCSession(peer: myPeer, securityIdentity: nil, encryptionPreference: .required)
            s.delegate = self
            guestSession = s
        }
    }

    private func main(_ f: @escaping () -> Void) { DispatchQueue.main.async(execute: f) }

    func start() {
        if isHost {
            let a = MCNearbyServiceAdvertiser(peer: myPeer, discoveryInfo: ["c": tag], serviceType: "drawnya")
            a.delegate = self
            a.startAdvertisingPeer()
            advertiser = a
            main { self.onState?(.waiting) }
        } else {
            let b = MCNearbyServiceBrowser(peer: myPeer, serviceType: "drawnya")
            b.delegate = self
            b.startBrowsingForPeers()
            browser = b
            main { self.onState?(.searching) }
        }
    }

    func send(_ data: Data, to link: String?) {
        if isHost {
            if let l = link {
                if let k = links[l] { try? k.session.send(data, toPeers: [k.peer], with: .reliable) }
            } else {
                for (_, k) in links { try? k.session.send(data, toPeers: [k.peer], with: .reliable) }
            }
        } else if let s = guestSession, let h = hostPeer {
            try? s.send(data, toPeers: [h], with: .reliable)
        }
    }

    func drop(_ link: String) {
        guard let k = links.removeValue(forKey: link) else { return }
        hostSessions.removeAll { $0 === k.session }
        k.session.disconnect()
    }

    func stop() {
        stopped = true
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        for s in hostSessions { s.disconnect() }
        guestSession?.disconnect()
        advertiser = nil
        browser = nil
        hostSessions.removeAll()
        links.removeAll()
        hostPeer = nil
    }

    // 房主：收到邀請
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        main {
            if self.stopped || self.hostSessions.count >= kWireMaxLinks {
                invitationHandler(false, nil)
                return
            }
            let s = MCSession(peer: self.myPeer, securityIdentity: nil, encryptionPreference: .required)
            s.delegate = self
            self.hostSessions.append(s)
            invitationHandler(true, s)
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        main { self.onState?(.failed("無法開始等待連線")) }
    }

    // 加入者：找到房間
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        main {
            guard !self.isHost, self.hostPeer == nil, !self.stopped, info?["c"] == self.tag,
                  let s = self.guestSession else { return }
            self.onState?(.connecting)
            browser.invitePeer(peerID, to: s, withContext: nil, timeout: 25)
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        main { self.onState?(.failed("無法開始尋找房間")) }
    }

    // 連線狀態
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        main {
            if self.stopped { return }
            if self.isHost {
                let name = peerID.displayName
                switch state {
                case .connected:
                    self.links[name] = Link(peer: peerID, session: session)
                    self.onLinkUp?(name)
                case .notConnected:
                    if let k = self.links[name], k.session === session {
                        self.links.removeValue(forKey: name)
                        self.hostSessions.removeAll { $0 === session }
                        self.onLinkDown?(name)
                    } else if !self.links.values.contains(where: { $0.session === session }) {
                        self.hostSessions.removeAll { $0 === session }
                    }
                default:
                    break
                }
            } else {
                switch state {
                case .connected:
                    self.hostPeer = peerID
                    self.browser?.stopBrowsingForPeers()
                    self.onLinkUp?("host")
                case .notConnected:
                    if self.hostPeer == peerID {
                        self.hostPeer = nil
                        self.onLinkDown?("host")
                    } else if self.hostPeer == nil {
                        // 邀請失敗：繼續找
                        self.onState?(.searching)
                    }
                default:
                    break
                }
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let link = isHost ? peerID.displayName : "host"
        main { self.onData?(link, data) }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

// MARK: - 網路（同一個區域網路／Wi‑Fi／熱點，Bonjour + TCP）

final class TCPWire: Wire {
    var onState: ((WireState) -> Void)?
    var onLinkUp: ((String) -> Void)?
    var onLinkDown: ((String) -> Void)?
    var onData: ((String, Data) -> Void)?

    private let isHost: Bool
    private let serviceName: String
    private let queue = DispatchQueue(label: "drawnya.tcp")
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var conns: [String: NWConnection] = [:]
    private var buffers: [String: Data] = [:]
    private var stopped = false

    init(code: String, host: Bool) {
        self.isHost = host
        self.serviceName = "dn" + code
    }

    private func main(_ f: @escaping () -> Void) { DispatchQueue.main.async(execute: f) }

    func start() {
        if isHost { startHost() } else { startGuest() }
    }

    private func startHost() {
        do {
            let l = try NWListener(using: .tcp)
            l.service = NWListener.Service(name: serviceName, type: "_drawnya._tcp")
            l.stateUpdateHandler = { [weak self] st in
                switch st {
                case .ready: self?.main { self?.onState?(.waiting) }
                case .failed: self?.main { self?.onState?(.failed("無法開始等待連線")) }
                default: break
                }
            }
            l.newConnectionHandler = { [weak self] c in
                guard let self = self else { return }
                if self.conns.count >= kWireMaxLinks || self.stopped {
                    c.cancel()
                } else {
                    self.attach(c, id: UUID().uuidString)
                }
            }
            listener = l
            l.start(queue: queue)
        } catch {
            main { self.onState?(.failed("無法開始等待連線")) }
        }
    }

    private func startGuest() {
        let b = NWBrowser(for: .bonjour(type: "_drawnya._tcp", domain: nil), using: .tcp)
        b.stateUpdateHandler = { [weak self] st in
            switch st {
            case .ready: self?.main { self?.onState?(.searching) }
            case .failed: self?.main { self?.onState?(.failed("無法開始尋找房間")) }
            default: break
            }
        }
        b.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self = self, self.conns.isEmpty, !self.stopped else { return }
            for r in results {
                if case let .service(name, _, _, _) = r.endpoint, name == self.serviceName {
                    let c = NWConnection(to: r.endpoint, using: .tcp)
                    self.attach(c, id: "host")
                    self.main { self.onState?(.connecting) }
                    break
                }
            }
        }
        browser = b
        b.start(queue: queue)
    }

    private func attach(_ c: NWConnection, id: String) {
        conns[id] = c
        buffers[id] = Data()
        c.stateUpdateHandler = { [weak self] st in
            guard let self = self else { return }
            switch st {
            case .ready:
                if !self.isHost { self.browser?.cancel() }
                self.main { self.onLinkUp?(id) }
                self.receiveLoop(c, id: id)
            case .failed, .cancelled:
                self.closeLink(id, ifSame: c)
            default:
                break
            }
        }
        c.start(queue: queue)
    }

    private func closeLink(_ id: String, ifSame c: NWConnection) {
        guard conns[id] === c else { return }
        conns.removeValue(forKey: id)
        buffers.removeValue(forKey: id)
        c.cancel()
        if !stopped { main { self.onLinkDown?(id) } }
    }

    private func receiveLoop(_ c: NWConnection, id: String) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self, self.conns[id] === c else { return }
            if let d = data, !d.isEmpty {
                self.buffers[id, default: Data()].append(d)
                self.drain(id, c)
            }
            if isComplete || error != nil {
                self.closeLink(id, ifSame: c)
                return
            }
            self.receiveLoop(c, id: id)
        }
    }

    private func drain(_ id: String, _ c: NWConnection) {
        while var buffer = buffers[id], buffer.count >= 4 {
            let s = buffer.startIndex
            let len = (Int(buffer[s]) << 24) | (Int(buffer[s + 1]) << 16) | (Int(buffer[s + 2]) << 8) | Int(buffer[s + 3])
            if len < 0 || len > 128 * 1024 * 1024 {
                closeLink(id, ifSame: c)
                return
            }
            if buffer.count < 4 + len { return }
            let payload = Data(buffer[(s + 4)..<(s + 4 + len)])
            buffer = Data(buffer[(s + 4 + len)...])
            buffers[id] = buffer
            main { self.onData?(id, payload) }
        }
    }

    func send(_ data: Data, to link: String?) {
        queue.async { [weak self] in
            guard let self = self else { return }
            var frame = Data()
            let n = data.count
            frame.append(UInt8((n >> 24) & 0xFF))
            frame.append(UInt8((n >> 16) & 0xFF))
            frame.append(UInt8((n >> 8) & 0xFF))
            frame.append(UInt8(n & 0xFF))
            frame.append(data)
            var targets: [NWConnection] = []
            if let l = link {
                if let c = self.conns[l] { targets = [c] }
            } else {
                targets = Array(self.conns.values)
            }
            for c in targets {
                c.send(content: frame, completion: .contentProcessed { _ in })
            }
        }
    }

    func drop(_ link: String) {
        queue.async { [weak self] in
            guard let self = self, let c = self.conns.removeValue(forKey: link) else { return }
            self.buffers.removeValue(forKey: link)
            c.cancel()
        }
    }

    func stop() {
        stopped = true
        queue.async { [weak self] in
            self?.listener?.cancel()
            self?.browser?.cancel()
            for (_, c) in self?.conns ?? [:] { c.cancel() }
            self?.conns.removeAll()
            self?.buffers.removeAll()
        }
    }
}

// MARK: - 網際網路（經由中繼伺服器，WebSocket）

final class RelayWire: NSObject, Wire, URLSessionWebSocketDelegate {
    var onState: ((WireState) -> Void)?
    var onLinkUp: ((String) -> Void)?
    var onLinkDown: ((String) -> Void)?
    var onData: ((String, Data) -> Void)?

    private let isHost: Bool
    private let code: String
    private let urlString: String
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var stopped = false
    private var joined = false
    private var pingTimer: Timer?

    init(code: String, host: Bool, urlString: String) {
        self.isHost = host
        self.code = code
        self.urlString = urlString
        super.init()
    }

    /// 把使用者輸入的網址整理成 wss:// 開頭
    static func normalize(_ raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if s.hasPrefix("https://") { s = "wss://" + s.dropFirst("https://".count) }
        else if s.hasPrefix("http://") { s = "wss://" + s.dropFirst("http://".count) }
        else if s.hasPrefix("ws://") { s = "wss://" + s.dropFirst("ws://".count) }
        else if !s.hasPrefix("wss://") { s = "wss://" + s }
        guard let u = URL(string: s), let h = u.host, !h.isEmpty else { return nil }
        return u
    }

    private func main(_ f: @escaping () -> Void) { DispatchQueue.main.async(execute: f) }

    func start() {
        guard let url = RelayWire.normalize(urlString) else {
            main { self.onState?(.failed("尚未設定網際網路連線的伺服器位址")) }
            return
        }
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.waitsForConnectivity = false
        let s = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
        session = s
        let t = s.webSocketTask(with: url)
        t.maximumMessageSize = 64 * 1024 * 1024
        task = t
        t.resume()
        main {
            self.onState?(self.isHost ? .connecting : .searching)
            self.pingTimer = Timer.scheduledTimer(withTimeInterval: 25, repeats: true) { [weak self] _ in
                self?.task?.sendPing { _ in }
            }
        }
        receiveNext(t)
    }

    // 連上伺服器之後，先報上房間代碼與身分
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        let join: [String: String] = ["t": "join", "room": code, "role": isHost ? "host" : "guest"]
        if let d = try? JSONSerialization.data(withJSONObject: join), let s = String(data: d, encoding: .utf8) {
            webSocketTask.send(.string(s)) { _ in }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if error != nil { connectionLost(task as? URLSessionWebSocketTask) }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        connectionLost(webSocketTask)
    }

    private func connectionLost(_ t: URLSessionWebSocketTask?) {
        main {
            if self.stopped || t !== self.task { return }
            self.stopped = true
            self.pingTimer?.invalidate()
            if !self.joined {
                self.onState?(.failed("無法連到伺服器，請檢查位址和網路"))
            } else if self.isHost {
                self.onState?(.failed("與伺服器的連線中斷"))
            } else {
                self.onLinkDown?("host")
            }
        }
    }

    private func receiveNext(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            guard let self = self, t === self.task else { return }
            switch result {
            case .failure:
                self.connectionLost(t)
            case .success(let msg):
                switch msg {
                case .string(let s): self.handleText(s)
                case .data(let d): self.handleBinary(d)
                @unknown default: break
                }
                self.receiveNext(t)
            }
        }
    }

    private func handleText(_ s: String) {
        guard let d = s.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let t = o["t"] as? String else { return }
        let id = o["id"] as? String
        main {
            if self.stopped { return }
            switch t {
            case "ready":
                self.joined = true
                if self.isHost { self.onState?(.waiting) }
            case "up":
                self.onLinkUp?(self.isHost ? (id ?? "") : "host")
            case "down":
                if self.isHost { self.onLinkDown?(id ?? "") } else { self.onLinkDown?("host") }
            case "err":
                self.stopped = true
                self.pingTimer?.invalidate()
                self.task?.cancel(with: .goingAway, reason: nil)
                self.onState?(.failed((o["m"] as? String) ?? "無法連線"))
            default:
                break
            }
        }
    }

    private func handleBinary(_ d: Data) {
        if isHost {
            guard let n = d.first.map(Int.init), d.count >= 1 + n else { return }
            let s = d.startIndex
            guard let id = String(data: d[(s + 1)..<(s + 1 + n)], encoding: .utf8) else { return }
            let payload = Data(d[(s + 1 + n)...])
            main { if !self.stopped { self.onData?(id, payload) } }
        } else {
            main { if !self.stopped { self.onData?("host", d) } }
        }
    }

    func send(_ data: Data, to link: String?) {
        guard let t = task, joined else { return }
        if isHost {
            var frame = Data()
            if let l = link, let idb = l.data(using: .utf8), idb.count < 256 {
                frame.append(UInt8(idb.count))
                frame.append(idb)
            } else {
                frame.append(0)
            }
            frame.append(data)
            t.send(.data(frame)) { _ in }
        } else {
            t.send(.data(data)) { _ in }
        }
    }

    func drop(_ link: String) {
        guard isHost, let t = task, joined else { return }
        let kick: [String: String] = ["t": "kick", "id": link]
        if let d = try? JSONSerialization.data(withJSONObject: kick), let s = String(data: d, encoding: .utf8) {
            t.send(.string(s)) { _ in }
        }
    }

    func stop() {
        stopped = true
        pingTimer?.invalidate()
        task?.cancel(with: .goingAway, reason: nil)
        session?.invalidateAndCancel()
        task = nil
    }
}
