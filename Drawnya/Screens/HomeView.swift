import SwiftUI

struct HomeView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 30)
            VStack(spacing: 14) {
                IconShape(kind: .nib)
                    .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 74, height: 74)
                Text("Drawnya")
                    .font(.system(size: 54, weight: .semibold, design: .serif))
                    .foregroundColor(.clear)
                    .overlay(Theme.goldGradient.mask(
                        Text("Drawnya").font(.system(size: 54, weight: .semibold, design: .serif))
                    ))
                Ornament().frame(width: 220)
            }
            Spacer(minLength: 30)

            VStack(spacing: 12) {
                Button { app.go(.solo) } label: { Text("獨自作畫") }
                    .buttonStyle(GoldButtonStyle(filled: true))
                Button { app.go(.host) } label: { Text("建立房間") }
                    .buttonStyle(GoldButtonStyle())
                Button { app.go(.join) } label: { Text("加入房間") }
                    .buttonStyle(GoldButtonStyle())
            }
            .frame(maxWidth: 340)

            Spacer(minLength: 24)

            HStack(spacing: 12) {
                Button { app.go(.profile) } label: {
                    HStack(spacing: 10) {
                        AvatarView(avatar: app.profile.avatar, frame: app.profile.frame, size: 34)
                        Text(app.profile.name.isEmpty ? "個人資料" : app.profile.name)
                            .font(Theme.label(15))
                            .foregroundColor(Theme.parchment)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .goldFrame(radius: 18, inner: false)
                }
                .buttonStyle(.plain)

                Button { app.go(.blocks) } label: {
                    HStack(spacing: 8) {
                        DIcon(kind: .ban, size: 20)
                        Text("封鎖名單").font(Theme.label(15)).foregroundColor(Theme.parchment)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .goldFrame(radius: 18, inner: false)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 420)
            Spacer(minLength: 30)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Theme.gold.opacity(0.5), lineWidth: 1)
                .padding(6)
                .allowsHitTesting(false)
        )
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
        PageShell(title: host ? "建立房間" : "新畫布") {
            VStack(alignment: .leading, spacing: 18) {
                Text("畫布大小").font(Theme.title(18)).foregroundColor(Theme.parchment)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(presets) { p in
                        sizeChip(title: p.title, on: selected == p.id) { selected = p.id }
                    }
                    sizeChip(title: "自訂", on: selected < 0) { selected = -1 }
                }
                if selected < 0 {
                    HStack(spacing: 10) {
                        numberField($customW)
                        Text("×").font(Theme.title(20)).foregroundColor(Theme.goldLight)
                        numberField($customH)
                    }
                    Text("每邊 64 到 4096 像素").font(Theme.body(13)).foregroundColor(Theme.parchmentDim)
                }

                if host {
                    Ornament()
                    Text("連線方式").font(Theme.title(18)).foregroundColor(Theme.parchment)
                    HStack(spacing: 10) {
                        ForEach(RoomKind.allCases, id: \.self) { k in
                            let on = kind == k
                            Button { kind = k } label: {
                                HStack(spacing: 8) {
                                    DIcon(kind: k.icon, size: 20, color: on ? Theme.ink : Theme.parchment)
                                    Text(k.title)
                                }
                                .font(Theme.label(16))
                                .foregroundColor(on ? Theme.ink : Theme.parchment)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.panelHigh)))
                                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(Theme.gold.opacity(on ? 0.9 : 0.45), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button { start() } label: { Text(host ? "建立" : "開始作畫") }
                    .buttonStyle(GoldButtonStyle(filled: true))
                    .padding(.top, 6)
            }
        }
    }

    private func sizeChip(title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.label(16))
                .foregroundColor(on ? Theme.ink : Theme.parchment)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.panelHigh)))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Theme.gold.opacity(on ? 0.9 : 0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func numberField(_ text: Binding<String>) -> some View {
        TextField("", text: text)
            .keyboardType(.numberPad)
            .font(Theme.title(18))
            .foregroundColor(Theme.parchment)
            .multilineTextAlignment(.center)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panelHigh))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1))
    }

    private func start() {
        let s = size
        let doc = Doc(width: s.w, height: s.h, withDefaults: true)
        if host {
            let room = Room(role: .host, kind: kind, code: makeRoomCode(), profile: app.profile, blocks: app.blocks)
            let model = CanvasModel(doc: doc, room: room)
            room.start()
            app.openCanvas(model)
        } else {
            app.openCanvas(CanvasModel(doc: doc, room: nil))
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
        PageShell(title: "加入房間", onBack: { room?.stop(sayBye: false); app.go(.home) }) {
            VStack(alignment: .leading, spacing: 18) {
                if let r = room {
                    JoinStatus(room: r, onSnapshot: { snap in
                        guard let doc = Doc(snapshot: snap) else { return }
                        app.openCanvas(CanvasModel(doc: doc, room: r))
                    }, onCancel: {
                        r.stop(sayBye: false)
                        room = nil
                    })
                } else {
                    Text("連線方式").font(Theme.title(18)).foregroundColor(Theme.parchment)
                    HStack(spacing: 10) {
                        ForEach(RoomKind.allCases, id: \.self) { k in
                            let on = kind == k
                            Button { kind = k } label: {
                                HStack(spacing: 8) {
                                    DIcon(kind: k.icon, size: 20, color: on ? Theme.ink : Theme.parchment)
                                    Text(k.title)
                                }
                                .font(Theme.label(16))
                                .foregroundColor(on ? Theme.ink : Theme.parchment)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.panelHigh)))
                                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(Theme.gold.opacity(on ? 0.9 : 0.45), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Ornament()
                    Text("房間代碼").font(Theme.title(18)).foregroundColor(Theme.parchment)
                    TextField("", text: $code)
                        .keyboardType(.numberPad)
                        .font(.system(size: 34, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.goldLight)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.panelHigh))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1))
                        .onChange(of: code) { v in
                            let f = String(v.filter { $0.isNumber }.prefix(6))
                            if f != v { code = f }
                        }
                    Button { join() } label: { Text("加入") }
                        .buttonStyle(GoldButtonStyle(filled: true))
                        .disabled(code.count != 6)
                        .opacity(code.count == 6 ? 1 : 0.5)
                }
            }
        }
    }

    private func join() {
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
                DIcon(kind: .ban, size: 44, color: Theme.parchmentDim)
            } else {
                ProgressView().tint(Theme.goldLight).scaleEffect(1.4).padding(.vertical, 8)
            }
            Text(text).font(Theme.title(20)).foregroundColor(Theme.parchment)
            if let p = room.peer {
                HStack(spacing: 10) {
                    AvatarView(avatar: p.avatar, frame: p.frame, size: 44)
                    Text(p.name).font(Theme.label(16)).foregroundColor(Theme.parchment)
                }
            }
            Button { onCancel() } label: { Text(failed ? "返回" : "取消") }
                .buttonStyle(GoldButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 30)
        .onChange(of: room.snapshot != nil) { has in
            if has, let s = room.snapshot { onSnapshot(s) }
        }
    }
}
