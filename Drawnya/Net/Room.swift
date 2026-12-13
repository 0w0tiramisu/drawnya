import SwiftUI
import UIKit

enum RoomKind: String, CaseIterable {
    case bluetooth, network, internet
    var title: String {
        switch self {
        case .bluetooth: return "藍芽"
        case .network: return "區域網路"
        case .internet: return "網際網路"
        }
    }
    var icon: DIconKind {
        switch self {
        case .bluetooth: return .bluetooth
        case .network: return .network
        case .internet: return .globe
        }
    }
}

enum RoomRole { case host, guest }

enum RoomPhase: Equatable {
    case idle
    case waiting
    case searching
    case connecting
    case awaitingApproval
    case connected
    case closed
    case failed(String)
}

struct PeerInfo: Identifiable {
    var deviceID: String
    var name: String
    var avatar: UIImage?
    var frame: UIImage?
    var isHost: Bool = false
    var id: String { deviceID }
}

/// 房主：等待同意的加入請求
struct JoinRequest: Identifiable {
    var link: String
    var info: PeerInfo
    var hello: Hello
    var id: String { link }
}

/// 一個連線房間：最多 5 人（房主加最多 4 位加入者）。
/// 所有加入者都連到房主，房主負責把每個人的筆劃轉給其他人。
final class Room: ObservableObject {
    static let maxMembers = 5

    let role: RoomRole
    let kind: RoomKind
    let code: String

    @Published var phase: RoomPhase = .idle
    /// 房間裡除了自己以外的成員（加入者看得到房主和其他加入者）
    @Published var peers: [PeerInfo] = []
    @Published var snapshot: DocSnapshot? = nil
    /// 房主：其他人加入前是否需要同意
    @Published var requireApproval: Bool = Prefs.shared.requireApproval
    /// 房主：等待同意的人
    @Published var requests: [JoinRequest] = []

    var peer: PeerInfo? { peers.first }

    /// 房間還在運作（等待中、連線中、已連線）
    var isLive: Bool {
        switch phase {
        case .idle, .closed, .failed: return false
        default: return true
        }
    }

    /// 通過握手之後的所有繪圖訊息（附上是誰送的）
    var onMessage: ((String, Msg) -> Void)? {
        didSet {
            if let f = onMessage, !pendingMessages.isEmpty {
                let list = pendingMessages
                pendingMessages.removeAll()
                for (a, m) in list { f(a, m) }
            }
        }
    }
    private var pendingMessages: [(String, Msg)] = []
    /// 房主：有新成員通過握手，要把畫布傳給他（參數是線路代號）
    var onPeerReady: ((String) -> Void)?
    var onPeerJoined: ((PeerInfo) -> Void)?
    var onPeerLeft: ((PeerInfo) -> Void)?

    private let profile: ProfileStore
    private let blocks: BlockStore
    private var wire: Wire?
    private var generation = 0

    // 房主用：線路 → 成員裝置、成員的握手資料、等待畫布時暫存的訊息
    private var linkOwner: [String: String] = [:]
    private var hellos: [String: Hello] = [:]
    private var awaiting: [String: [Data]] = [:]

    init(role: RoomRole, kind: RoomKind, code: String, profile: ProfileStore, blocks: BlockStore) {
        self.role = role
        self.kind = kind
        self.code = code
        self.profile = profile
        self.blocks = blocks
    }

    func start() {
        generation += 1
        let gen = generation
        let w: Wire
        switch kind {
        case .bluetooth: w = MCWire(code: code, host: role == .host)
        case .network: w = TCPWire(code: code, host: role == .host)
        case .internet: w = RelayWire(code: code, host: role == .host, urlString: Prefs.shared.relayURL)
        }
        w.onState = { [weak self] st in
            guard let self = self, gen == self.generation else { return }
            self.handleState(st)
        }
        w.onLinkUp = { [weak self] link in
            guard let self = self, gen == self.generation else { return }
            self.handleLinkUp(link)
        }
        w.onLinkDown = { [weak self] link in
            guard let self = self, gen == self.generation else { return }
            self.handleLinkDown(link)
        }
        w.onData = { [weak self] link, d in
            guard let self = self, gen == self.generation else { return }
            self.handleData(link, d)
        }
        wire = w
        w.start()
    }

    func stop(sayBye: Bool = true) {
        if sayBye, let d = encode(.bye) { wire?.send(d, to: nil) }
        generation += 1
        let w = wire
        wire = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { w?.stop() }
        peers = []
        linkOwner = [:]
        hellos = [:]
        awaiting = [:]
        requests = []
        phase = .closed
    }

    // MARK: 送出

    private func encode(_ m: Msg) -> Data? {
        try? JSONEncoder().encode(Packet(from: profile.deviceID, msg: m))
    }

    private func sendLink(_ m: Msg, to link: String) {
        if let d = encode(m) { wire?.send(d, to: link) }
    }

    /// 房主：送給所有已通過握手的成員（正在等畫布的先暫存）
    private func fanOut(_ d: Data, except: String?) {
        for (link, _) in linkOwner where link != except {
            if awaiting[link] != nil {
                awaiting[link]?.append(d)
            } else {
                wire?.send(d, to: link)
            }
        }
    }

    func send(_ m: Msg) {
        guard let d = encode(m) else { return }
        if role == .host {
            fanOut(d, except: nil)
        } else if !peers.isEmpty {
            wire?.send(d, to: nil)
        }
    }

    /// 房主：把畫布傳給剛加入的成員，再補上等待期間累積的訊息
    func deliverSync(_ snap: DocSnapshot, to link: String) {
        sendLink(.sync(snap), to: link)
        if let held = awaiting.removeValue(forKey: link) {
            for d in held { wire?.send(d, to: link) }
        }
    }

    /// 封鎖成員：房主會把對方請出房間；加入者則是封鎖後離開房間
    func blockPeer(_ deviceID: String) {
        guard let p = peers.first(where: { $0.deviceID == deviceID }) else { return }
        blocks.block(id: p.deviceID, name: p.name)
        if role == .host {
            if let link = linkOwner.first(where: { $0.value == deviceID })?.key {
                sendLink(.refused, to: link)
                removeMember(link: link)
                dropLater(link)
            }
        } else {
            stop(sayBye: true)
        }
    }

    private func dropLater(_ link: String) {
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self, gen == self.generation else { return }
            self.wire?.drop(link)
        }
    }

    // MARK: 線路事件

    private func handleState(_ st: WireState) {
        switch st {
        case .waiting:
            if peers.isEmpty { phase = .waiting }
        case .searching:
            if peers.isEmpty { phase = .searching }
        case .connecting:
            if peers.isEmpty { phase = .connecting }
        case .connected:
            break
        case .closed:
            if role == .guest { hostGone() }
        case .failed(let msg):
            phase = .failed(msg)
        }
    }

    private func handleLinkUp(_ link: String) {
        if role == .guest && peers.isEmpty { phase = .connecting }
        sendLink(.hello(profile.makeHello()), to: link)
    }

    private func handleLinkDown(_ link: String) {
        if role == .host {
            requests.removeAll { $0.link == link }
            removeMember(link: link)
        } else {
            hostGone()
        }
    }

    private func hostGone() {
        let gone = peers
        peers = []
        phase = .closed
        for p in gone { onPeerLeft?(p) }
    }

    private func makePeer(_ h: Hello, isHost: Bool) -> PeerInfo {
        PeerInfo(deviceID: h.deviceID,
                 name: h.name.isEmpty ? "無名氏" : ProfileStore.clamp(h.name),
                 avatar: h.avatar.flatMap { UIImage(data: $0) },
                 frame: h.frame.flatMap { UIImage(data: $0) },
                 isHost: isHost)
    }

    /// 房主：成員離開
    private func removeMember(link: String) {
        guard let id = linkOwner.removeValue(forKey: link) else { return }
        awaiting.removeValue(forKey: link)
        hellos.removeValue(forKey: id)
        let info = peers.first { $0.deviceID == id }
        peers.removeAll { $0.deviceID == id }
        if let d = encode(.peerLeft(deviceID: id)) { fanOut(d, except: nil) }
        if peers.isEmpty { phase = .waiting }
        if let i = info { onPeerLeft?(i) }
    }

    private func reject(_ link: String, _ m: Msg) {
        sendLink(m, to: link)
        dropLater(link)
    }

    private func failAsGuest(_ text: String) {
        stop(sayBye: false)
        phase = .failed(text)
    }

    // MARK: 收到資料

    private func handleData(_ link: String, _ d: Data) {
        guard let pkt = try? JSONDecoder().decode(Packet.self, from: d) else { return }
        let m = pkt.msg
        switch m {
        case .hello(let h):
            if role == .host { acceptGuest(link, h) } else { acceptHost(h) }

        case .peerJoined(let h):
            guard role == .guest else { return }
            if blocks.isBlocked(h.deviceID) {
                failAsGuest("房間裡有你封鎖的使用者")
                return
            }
            if !peers.contains(where: { $0.deviceID == h.deviceID }) {
                let info = makePeer(h, isHost: false)
                peers.append(info)
                onPeerJoined?(info)
            }

        case .peerLeft(let id):
            guard role == .guest else { return }
            if let i = peers.first(where: { $0.deviceID == id }) {
                peers.removeAll { $0.deviceID == id }
                onPeerLeft?(i)
            }

        case .refused:
            if role == .guest { failAsGuest("無法與對方連線") }

        case .pending:
            if role == .guest { phase = .awaitingApproval }

        case .approved:
            if role == .guest, !peers.isEmpty { phase = .connected }

        case .denied:
            if role == .guest { failAsGuest("房主沒有同意你加入") }

        case .full:
            if role == .guest { failAsGuest("房間已滿（最多 \(Room.maxMembers) 人）") }

        case .bye:
            if role == .host {
                requests.removeAll { $0.link == link }
                removeMember(link: link)
                wire?.drop(link)
            } else {
                hostGone()
            }

        case .sync(let s):
            if role == .guest, !peers.isEmpty { snapshot = s }

        default:
            if role == .host {
                guard let author = linkOwner[link] else { return }
                fanOut(d, except: link)
                deliver(author, m)
            } else if !peers.isEmpty {
                deliver(pkt.from, m)
            }
        }
    }

    private func deliver(_ author: String, _ m: Msg) {
        if let f = onMessage { f(author, m) } else { pendingMessages.append((author, m)) }
    }

    /// 房主：處理加入者的握手
    private func acceptGuest(_ link: String, _ h: Hello) {
        if linkOwner[link] != nil || requests.contains(where: { $0.link == link }) { return }
        if blocks.isBlocked(h.deviceID) {
            reject(link, .refused)
            return
        }
        if requireApproval {
            if requests.count >= Room.maxMembers - 1 || peers.count >= Room.maxMembers - 1 {
                reject(link, .full)
                return
            }
            requests.append(JoinRequest(link: link, info: makePeer(h, isHost: false), hello: h))
            sendLink(.pending, to: link)
            return
        }
        admit(link, h)
    }

    /// 房主：同意某位加入請求
    func approve(_ link: String) {
        guard let r = requests.first(where: { $0.link == link }) else { return }
        requests.removeAll { $0.link == link }
        sendLink(.approved, to: link)
        admit(link, r.hello)
    }

    /// 房主：拒絕（可同時封鎖）
    func deny(_ link: String, block: Bool = false) {
        guard let r = requests.first(where: { $0.link == link }) else { return }
        requests.removeAll { $0.link == link }
        if block { blocks.block(id: r.info.deviceID, name: r.info.name) }
        reject(link, .denied)
    }

    private func admit(_ link: String, _ h: Hello) {
        // 同一台裝置重新連線：先清掉舊的
        if let old = linkOwner.first(where: { $0.value == h.deviceID })?.key {
            removeMember(link: old)
            wire?.drop(old)
        }
        if peers.count >= Room.maxMembers - 1 {
            reject(link, .full)
            return
        }
        let info = makePeer(h, isHost: false)
        // 讓新成員知道房間裡已經有誰
        for (_, other) in hellos { sendLink(.peerJoined(other), to: link) }
        // 讓其他成員知道有新人
        if let d = encode(.peerJoined(h)) { fanOut(d, except: link) }
        hellos[h.deviceID] = h
        linkOwner[link] = h.deviceID
        awaiting[link] = []
        peers.append(info)
        phase = .connected
        onPeerJoined?(info)
        onPeerReady?(link)
    }

    /// 加入者：收到房主的握手
    private func acceptHost(_ h: Hello) {
        if blocks.isBlocked(h.deviceID) {
            failAsGuest("無法與對方連線")
            return
        }
        let info = makePeer(h, isHost: true)
        peers.removeAll { $0.deviceID == h.deviceID }
        peers.insert(info, at: 0)
        phase = .connected
    }
}
