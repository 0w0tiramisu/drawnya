import SwiftUI

struct HomeView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var prefs: Prefs

    var body: some View {
        ZStack {
            PatternBackground(pattern: prefs.pattern, image: prefs.bgImage)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    IconShape(kind: .nib)
                        .stroke(Theme.silverGradient, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                        .frame(width: 34, height: 34)
                    Text("Drawnya")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundColor(Theme.fg)
                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 12)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        pill(.plus, "新增畫布") { app.guardLive { app.go(.solo) } }
                        pill(.network, "建立連線房間") { app.guardLive { app.go(.host) } }
                        pill(.hash, "加入連線房間") { app.guardLive { app.go(.join) } }
                        pill(.gear, "設定") { app.go(.settings) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 2)
                }

                GalleryView(store: app.store)
            }
        }
    }

    private func pill(_ icon: DIconKind, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                DIcon(kind: icon, size: 22, color: Theme.fg)
                Text(title).font(Theme.label(16)).foregroundColor(Theme.fg).lineLimit(1)
            }
            .padding(.horizontal, 18)
            .frame(height: 52)
            .silverFrame(radius: 16, fill: Theme.panel)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: 畫布大小與房間設定

struct SizePreset: Identifiable, Hashable {
    let id: Int
    let w: Int
    let h: Int
    var title: String { "\(w) × \(h)" }
}

struct SetupView: View {
    @EnvironmentObject var app: AppState
    let host: Bool

    private let presets: [SizePreset] = [
        SizePreset(id: 0, w: 1024, h: 1024),
        SizePreset(id: 1, w: 1920, h: 1080),
        SizePreset(id: 2, w: 1080, h: 1920),
        SizePreset(id: 3, w: 2048, h: 1536),
        SizePreset(id: 4, w: 1536, h: 2048),
        SizePreset(id: 5, w: 2048, h: 2048),
        SizePreset(id: 6, w: 3000, h: 2000),
    ]
    @State private var selected = 5
    @State private var customW = "2048"
    @State private var customH = "2048"
    @State private var kind: RoomKind = .bluetooth
    @ObservedObject private var prefs = Prefs.shared

    private var size: (w: Int, h: Int) {
        if selected >= 0 {
            let p = presets[selected]
            return (p.w, p.h)
        }
        let w = min(max(Int(customW) ?? 1024, 64), 4096)
        let h = min(max(Int(customH) ?? 1024, 64), 4096)
        return (w, h)
    }

    var body: some View {
        PageShell(title: host ? "建立連線房間" : "新增畫布") {
            VStack(alignment: .leading, spacing: 18) {
                Text("畫布大小").font(Theme.title(18)).foregroundColor(Theme.fg)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(presets) { p in
                        sizeChip(title: p.title, on: selected == p.id) { selected = p.id }
                    }
                    sizeChip(title: "自訂", on: selected < 0) { selected = -1 }
                }
                if selected < 0 {
                    HStack(spacing: 10) {
                        numberField($customW)
                        Text("×").font(Theme.title(20)).foregroundColor(Theme.silverLight)
                        numberField($customH)
                    }
                    Text("每邊 64 到 4096 像素").font(Theme.body(13)).foregroundColor(Theme.fgDim)
                }

                if host {
                    Ornament()
                    Text("連線方式").font(Theme.title(18)).foregroundColor(Theme.fg)
                    HStack(spacing: 10) {
                        ForEach(RoomKind.allCases, id: \.self) { k in
                            let on = kind == k
                            Button { kind = k } label: {
                                HStack(spacing: 8) {
                                    DIcon(kind: k.icon, size: 20, color: on ? Theme.ink : Theme.fg)
                                    Text(k.title)
                                }
                                .font(Theme.label(16))
                                .foregroundColor(on ? Theme.ink : Theme.fg)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(on ? AnyShapeStyle(Theme.silverGradient) : AnyShapeStyle(Theme.panelHigh)))
                                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(Theme.silver.opacity(on ? 0.9 : 0.45), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if host {
                    SilverToggle(title: "加入前需要我同意", isOn: $prefs.requireApproval)
                }

                Button { start() } label: { Text(host ? "建立房間" : "開始作畫") }
                    .buttonStyle(SilverButtonStyle(filled: true))
                    .padding(.top, 6)
            }
        }
    }

    private func sizeChip(title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.label(16))
                .foregroundColor(on ? Theme.ink : Theme.fg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(on ? AnyShapeStyle(Theme.silverGradient) : AnyShapeStyle(Theme.panelHigh)))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Theme.silver.opacity(on ? 0.9 : 0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func numberField(_ text: Binding<String>) -> some View {
        TextField("", text: text)
            .keyboardType(.numberPad)
            .font(Theme.title(18))
            .foregroundColor(Theme.fg)
            .multilineTextAlignment(.center)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panelHigh))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.silver.opacity(0.6), lineWidth: 1))
    }

    private func start() {
        let s = size
        if host {
            if kind == .internet && RelayWire.normalize(Prefs.shared.relayURL) == nil {
                app.errorText = "請先到「設定」填入網際網路連線的伺服器位址"
                return
            }
            let room = Room(role: .host, kind: kind, code: makeRoomCode(), profile: app.profile, blocks: app.blocks)
            app.createCanvas(width: s.w, height: s.h, room: room)
        } else {
            app.createCanvas(width: s.w, height: s.h, room: nil)
        }
    }
}

// MARK: 加入房間

struct JoinView: View {
    @EnvironmentObject var app: AppState
    @State private var kind: RoomKind = .bluetooth
    @State private var code = ""
    @State private var room: Room? = nil

    var body: some View {
        PageShell(title: "加入連線房間", onBack: { room?.stop(sayBye: false); app.go(.home) }) {
            VStack(alignment: .leading, spacing: 18) {
                if let r = room {
                    JoinStatus(room: r, onSnapshot: { snap in
                        guard let doc = Doc(snapshot: snap) else { return }
                        app.openGuestCanvas(doc: doc, room: r)
                    }, onCancel: {
                        r.stop(sayBye: false)
                        room = nil
                    })
                } else {
                    Text("連線方式").font(Theme.title(18)).foregroundColor(Theme.fg)
                    HStack(spacing: 10) {
                        ForEach(RoomKind.allCases, id: \.self) { k in
                            let on = kind == k
                            Button { kind = k } label: {
                                HStack(spacing: 8) {
                                    DIcon(kind: k.icon, size: 20, color: on ? Theme.ink : Theme.fg)
                                    Text(k.title)
                                }
                                .font(Theme.label(16))
                                .foregroundColor(on ? Theme.ink : Theme.fg)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(on ? AnyShapeStyle(Theme.silverGradient) : AnyShapeStyle(Theme.panelHigh)))
                                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(Theme.silver.opacity(on ? 0.9 : 0.45), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Ornament()
                    Text("房間代碼").font(Theme.title(18)).foregroundColor(Theme.fg)
                    TextField("", text: $code)
                        .keyboardType(.numberPad)
                        .font(.system(size: 34, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.silverLight)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.panelHigh))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.silver.opacity(0.6), lineWidth: 1))
                        .onChange(of: code) { v in
                            let f = String(v.filter { $0.isNumber }.prefix(6))
                            if f != v { code = f }
                        }
                    Button { join() } label: { Text("加入") }
                        .buttonStyle(SilverButtonStyle(filled: true))
                        .disabled(code.count != 6)
                        .opacity(code.count == 6 ? 1 : 0.5)
                }
            }
        }
    }

    private func join() {
        if kind == .internet && RelayWire.normalize(Prefs.shared.relayURL) == nil {
            app.errorText = "請先到「設定」填入網際網路連線的伺服器位址"
            return
        }
        let r = Room(role: .guest, kind: kind, code: code, profile: app.profile, blocks: app.blocks)
        room = r
        r.start()
    }
}

struct JoinStatus: View {
    @ObservedObject var room: Room
    let onSnapshot: (DocSnapshot) -> Void
    let onCancel: () -> Void

    private var text: String {
        switch room.phase {
        case .idle, .searching: return "尋找房間中"
        case .waiting: return "等待中"
        case .connecting: return "連線中"
        case .awaitingApproval: return "等待房主同意"
        case .connected: return "已連線，接收畫布中"
        case .closed: return "連線已中斷"
        case .failed(let m): return m
        }
    }

    private var failed: Bool {
        switch room.phase {
        case .failed, .closed: return true
        default: return false
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            if failed {
                DIcon(kind: .ban, size: 44, color: Theme.fgDim)
            } else {
                ProgressView().tint(Theme.silverLight).scaleEffect(1.4).padding(.vertical, 8)
            }
            Text(text).font(Theme.title(20)).foregroundColor(Theme.fg)
            if let p = room.peer {
                HStack(spacing: 10) {
                    AvatarView(avatar: p.avatar, frame: p.frame, size: 44)
                    Text(p.name).font(Theme.label(16)).foregroundColor(Theme.fg)
                }
            }
            Button { onCancel() } label: { Text(failed ? "返回" : "取消") }
                .buttonStyle(SilverButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 30)
        .onChange(of: room.snapshot != nil) { has in
            if has, let s = room.snapshot { onSnapshot(s) }
        }
    }
}
