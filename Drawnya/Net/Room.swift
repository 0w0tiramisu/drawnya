import SwiftUI
import UIKit

enum RoomKind: String, CaseIterable {
    case bluetooth, network
    var title: String { self == .bluetooth ? "藍芽" : "網路" }
    var icon: DIconKind { self == .bluetooth ? .bluetooth : .network }
}

enum RoomRole { case host, guest }

enum RoomPhase: Equatable {
    case idle
    case waiting
    case searching
    case connecting
    case connected
    case closed
    case failed(String)
}

struct PeerInfo {
    var deviceID: String
    var name: String
    var avatar: UIImage?
    var frame: UIImage?
}

/// 一個連線房間（最多兩個人：房主與一位加入者）
final class Room: ObservableObject {
    let role: RoomRole
    let kind: RoomKind
    let code: String

    @Published var phase: RoomPhase = .idle
    @Published var peer: PeerInfo? = nil
    @Published var snapshot: DocSnapshot? = nil

    /// 通過握手之後的所有繪圖訊息
    var onMessage: ((Msg) -> Void)? {
        didSet {
            if let f = onMessage, !pendingMessages.isEmpty {
                let list = pendingMessages
                pendingMessages.removeAll()
                for m in list { f(m) }
            }
        }
    }
    private var pendingMessages: [Msg] = []
    /// 房主：對方通過握手，應該送出畫布內容
    var onPeerReady: (() -> Void)?
    var onPeerGone: (() -> Void)?

    private let profile: ProfileStore
    private let blocks: BlockStore
    private var wire: Wire?
    private var generation = 0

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
        let w: Wire = (kind == .bluetooth) ? MCWire(code: code, host: role == .host) : TCPWire(code: code, host: role == .host)
        w.onState = { [weak self] st in
            guard let self = self, gen == self.generation else { return }
            self.handleState(st)
        }
        w.onData = { [weak self] d in
            guard let self = self, gen == self.generation else { return }
            self.handleData(d)
        }
        wire = w
        w.start()
    }

    func stop(sayBye: Bool = true) {
        if sayBye { send(.bye) }
        generation += 1
        let w = wire
        wire = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { w?.stop() }
        peer = nil
        phase = .closed
    }

    func send(_ m: Msg) {
        guard let w = wire, let d = try? JSONEncoder().encode(m) else { return }
        w.send(d)
    }

    /// 在房間裡封鎖對方並離線
    func blockPeer() {
        guard let p = peer else { return }
        blocks.block(id: p.deviceID, name: p.name)
        send(.refused)
        peer = nil
        onPeerGone?()
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self, gen == self.generation else { return }
            if self.role == .host { self.rearm() } else { self.stop(sayBye: false) }
        }
    }

    private func handleState(_ st: WireState) {
        switch st {
        case .waiting:
            if peer == nil { phase = .waiting }
        case .searching:
            if peer == nil { phase = .searching }
        case .connecting:
            phase = .connecting
        case .connected:
            phase = .connecting
            send(.hello(profile.makeHello()))
        case .closed:
            let had = peer != nil
            peer = nil
            if had { onPeerGone?() }
            if role == .host {
                rearm()
            } else {
                phase = .closed
            }
        case .failed(let msg):
            phase = .failed(msg)
        }
    }

    /// 房主在對方離開後，重新開放房間
    private func rearm() {
        let old = wire
        generation += 1
        wire = nil
        old?.stop()
        phase = .waiting
        start()
    }

    private func handleData(_ d: Data) {
        guard let m = try? JSONDecoder().decode(Msg.self, from: d) else { return }
        switch m {
        case .hello(let h):
            if blocks.isBlocked(h.deviceID) {
                send(.refused)
                let gen = generation
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    guard let self = self, gen == self.generation else { return }
                    if self.role == .host { self.rearm() } else { self.stop(sayBye: false); self.phase = .failed("無法與對方連線") }
                }
                return
            }
            peer = PeerInfo(deviceID: h.deviceID, name: h.name.isEmpty ? "無名氏" : ProfileStore.clamp(h.name),
                            avatar: h.avatar.flatMap { UIImage(data: $0) },
                            frame: h.frame.flatMap { UIImage(data: $0) })
            phase = .connected
            if role == .host { onPeerReady?() }
        case .refused:
            if role == .host {
                let had = peer != nil
                peer = nil
                if had { onPeerGone?() }
                rearm()
            } else {
                stop(sayBye: false)
                phase = .failed("無法與對方連線")
            }
        case .bye:
            let had = peer != nil
            peer = nil
            if had { onPeerGone?() }
            if role == .host { rearm() } else { phase = .closed }
        case .sync(let s):
            if peer != nil { snapshot = s }
        default:
            if peer != nil {
                if let f = onMessage { f(m) } else { pendingMessages.append(m) }
            }
        }
    }
}
