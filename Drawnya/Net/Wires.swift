import Foundation
import MultipeerConnectivity
import Network

enum WireState: Equatable {
    case waiting          // 房主：等待對方
    case searching        // 加入者：尋找房間
    case connecting
    case connected
    case closed
    case failed(String)
}

protocol Wire: AnyObject {
    var onState: ((WireState) -> Void)? { get set }
    var onData: ((Data) -> Void)? { get set }
    func start()
    func send(_ data: Data)
    func stop()
}

// MARK: - 藍芽／近距離（MultipeerConnectivity）

final class MCWire: NSObject, Wire, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    var onState: ((WireState) -> Void)?
    var onData: ((Data) -> Void)?

    private let isHost: Bool
    private let tag: String
    private let myPeer = MCPeerID(displayName: "dn-" + String(UUID().uuidString.prefix(8)))
    private var session: MCSession!
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var remote: MCPeerID?
    private var stopped = false

    init(code: String, host: Bool) {
        self.isHost = host
        self.tag = codeTag(code)
        super.init()
        session = MCSession(peer: myPeer, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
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

    func send(_ data: Data) {
        guard let r = remote else { return }
        try? session.send(data, toPeers: [r], with: .reliable)
    }

    func stop() {
        stopped = true
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session.disconnect()
        advertiser = nil
        browser = nil
        remote = nil
    }

    // 房主
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        if remote == nil && !stopped {
            invitationHandler(true, session)
            main { self.onState?(.connecting) }
        } else {
            invitationHandler(false, nil)
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        main { self.onState?(.failed("無法開始等待連線")) }
    }

    // 加入者
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        guard !isHost, remote == nil, !stopped, info?["c"] == tag else { return }
        main { self.onState?(.connecting) }
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 25)
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        main { self.onState?(.failed("無法開始尋找房間")) }
    }

    // 連線狀態
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        switch state {
        case .connected:
            remote = peerID
            advertiser?.stopAdvertisingPeer()
            browser?.stopBrowsingForPeers()
            main { self.onState?(.connected) }
        case .notConnected:
            if remote == peerID {
                remote = nil
                main { self.onState?(.closed) }
            } else if !isHost && remote == nil && !stopped {
                // 邀請失敗：繼續找
                main { self.onState?(.searching) }
            }
        case .connecting:
            break
        @unknown default:
            break
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        main { self.onData?(data) }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

// MARK: - 網路（同一個區域網路／Wi‑Fi／熱點，Bonjour + TCP）

final class TCPWire: Wire {
    var onState: ((WireState) -> Void)?
    var onData: ((Data) -> Void)?

    private let isHost: Bool
    private let serviceName: String
    private let queue = DispatchQueue(label: "drawnya.tcp")
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var conn: NWConnection?
    private var buffer = Data()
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
                if self.conn != nil || self.stopped {
                    c.cancel()
                } else {
                    self.attach(c)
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
            guard let self = self, self.conn == nil, !self.stopped else { return }
            for r in results {
                if case let .service(name, _, _, _) = r.endpoint, name == self.serviceName {
                    let c = NWConnection(to: r.endpoint, using: .tcp)
                    self.attach(c)
                    self.main { self.onState?(.connecting) }
                    break
                }
            }
        }
        browser = b
        b.start(queue: queue)
    }

    private func attach(_ c: NWConnection) {
        conn = c
        c.stateUpdateHandler = { [weak self] st in
            guard let self = self else { return }
            switch st {
            case .ready:
                self.listener?.cancel()
                self.browser?.cancel()
                self.main { self.onState?(.connected) }
                self.receiveLoop(c)
            case .failed, .cancelled:
                if !self.stopped {
                    self.conn = nil
                    self.main { self.onState?(.closed) }
                }
            default:
                break
            }
        }
        c.start(queue: queue)
    }

    private func receiveLoop(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let d = data, !d.isEmpty {
                self.buffer.append(d)
                self.drain()
            }
            if isComplete || error != nil {
                if !self.stopped {
                    self.conn = nil
                    self.main { self.onState?(.closed) }
                }
                return
            }
            self.receiveLoop(c)
        }
    }

    private func drain() {
        while buffer.count >= 4 {
            let s = buffer.startIndex
            let len = (Int(buffer[s]) << 24) | (Int(buffer[s + 1]) << 16) | (Int(buffer[s + 2]) << 8) | Int(buffer[s + 3])
            if len < 0 || len > 128 * 1024 * 1024 {
                buffer = Data()
                conn?.cancel()
                return
            }
            if buffer.count < 4 + len { return }
            let payload = Data(buffer[(s + 4)..<(s + 4 + len)])
            buffer = Data(buffer[(s + 4 + len)...])
            main { self.onData?(payload) }
        }
    }

    func send(_ data: Data) {
        queue.async { [weak self] in
            guard let self = self, let c = self.conn else { return }
            var frame = Data()
            let n = data.count
            frame.append(UInt8((n >> 24) & 0xFF))
            frame.append(UInt8((n >> 16) & 0xFF))
            frame.append(UInt8((n >> 8) & 0xFF))
            frame.append(UInt8(n & 0xFF))
            frame.append(data)
            c.send(content: frame, completion: .contentProcessed { _ in })
        }
    }

    func stop() {
        stopped = true
        queue.async { [weak self] in
            self?.listener?.cancel()
            self?.browser?.cancel()
            self?.conn?.cancel()
            self?.conn = nil
        }
    }
}
