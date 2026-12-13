import SwiftUI
import UniformTypeIdentifiers

private enum Panel { case tool, color, layers, settings, room }

struct CanvasScreen: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var model: CanvasModel

    @State private var panel: Panel? = nil
    @State private var confirmLeave = false
    @State private var showExportChoice = false
    @State private var exportDoc = PNGDocument(data: Data())
    @State private var showFileExporter = false
    @State private var saver = PhotoSaver()

    var body: some View {
        ZStack(alignment: .topLeading) {
            CanvasRepresentable(model: model).ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)

            HStack(alignment: .top, spacing: 10) {
                toolRail
                if let p = panel, p != .layers, p != .room {
                    floatingPanel(p).frame(width: 292)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 10)
            .padding(.top, 84)

            if panel == .layers || panel == .room {
                HStack {
                    Spacer()
                    VStack {
                        floatingPanel(panel ?? .layers).frame(width: 292)
                        Spacer(minLength: 0)
                    }
                }
                .padding(.trailing, 10)
                .padding(.top, 84 + 175)
            }

            if let r = model.room, r.role == .host {
                JoinRequestOverlay(room: r)
            }

            if let t = model.toast {
                VStack {
                    Spacer()
                    Text(t)
                        .font(Theme.label(15))
                        .foregroundColor(Theme.fg)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .silverFrame(radius: 14, inner: false)
                        .padding(.bottom, 28)
                }
                .frame(maxWidth: .infinity)
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            if model.busy {
                VStack {
                    Spacer()
                    ProgressView().tint(Theme.silverLight).padding(14).silverFrame(radius: 14, inner: false)
                    Spacer().frame(height: 80)
                }
                .frame(maxWidth: .infinity)
                .allowsHitTesting(false)
            }
        }
        .background(Theme.ink.ignoresSafeArea())
        .animation(.easeOut(duration: 0.15), value: model.toast)
        .confirmationDialog("回到主頁面？", isPresented: $confirmLeave, titleVisibility: .visible) {
            if model.room?.isLive == true {
                Button("回到主頁面（保持連線）") { app.leaveCanvas() }
                Button("中斷連線並離開", role: .destructive) { app.leaveCanvas(disconnect: true) }
            } else {
                Button("回到主頁面") { app.leaveCanvas() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(model.room?.isLive == true
                 ? "畫布會自動儲存。保持連線的話，可以從主頁面最上方回到這張畫布。"
                 : "畫布會自動儲存。")
        }
        .confirmationDialog("儲存畫布為 PNG", isPresented: $showExportChoice, titleVisibility: .visible) {
            Button("存到相簿") { exportToPhotos() }
            Button("存到檔案") { exportToFiles() }
            Button("取消", role: .cancel) {}
        }
        .fileExporter(isPresented: $showFileExporter, document: exportDoc, contentType: .png,
                      defaultFilename: "Drawnya") { result in
            if case .success = result { model.showToast("已儲存") }
        }
    }

    // MARK: 上方列

    private func barItems(spacer: Bool) -> some View {
        HStack(spacing: 8) {
            IconButton(kind: .home, size: 48) { confirmLeave = true }
            if let r = model.room {
                RoomChip(room: r, active: panel == .room) { toggle(.room) }
            }
            if spacer { Spacer(minLength: 4) }
            IconButton(kind: .undo, size: 54, disabled: !model.canUndo) { model.undo() }
            IconButton(kind: .redo, size: 54, disabled: !model.canRedo) { model.redo() }
            IconButton(kind: .layers, active: panel == .layers, size: 48) { toggle(.layers) }
            IconButton(kind: model.inputMode == .pencil ? .stylus : .finger, active: panel == .settings, size: 48) { toggle(.settings) }
            IconButton(kind: .download, size: 48) { showExportChoice = true }
        }
    }

    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            barItems(spacer: true)
            ScrollView(.horizontal, showsIndicators: false) { barItems(spacer: false) }
        }
        .padding(8)
        .silverFrame(radius: 20)
    }

    private func toggle(_ p: Panel) {
        panel = (panel == p) ? nil : p
    }

    // MARK: 左側工具列

    private var toolRail: some View {
        ScrollView(.vertical, showsIndicators: false) {
        VStack(spacing: 8) {
            IconButton(kind: .brush, active: model.tool == .brush, size: 52) { selectTool(.brush) }
            IconButton(kind: .eraser, active: model.tool == .eraser, size: 52) { selectTool(.eraser) }
            IconButton(kind: .bucket, active: model.tool == .bucket, size: 52) { selectTool(.bucket) }
            IconButton(kind: .blend, active: model.tool == .blend, size: 52) { selectTool(.blend) }
            IconButton(kind: .picker, active: model.tool == .picker, size: 52) { selectTool(.picker) }
            Ornament().frame(width: 36)
            ColorChip(fill: model.color1, selected: model.slot == .first) { chipTap(.first) }
            ColorChip(fill: model.color2, selected: model.slot == .second) { chipTap(.second) }
            ColorChip(fill: nil, selected: model.slot == .clear) { chipTap(.clear) }
            IconButton(kind: .palette, active: panel == .color, size: 52) { toggle(.color) }
        }
        .padding(8)
        }
        .frame(maxHeight: 560)
        .fixedSize(horizontal: false, vertical: true)
        .silverFrame(radius: 22)
    }

    private func selectTool(_ t: Tool) {
        if model.tool == t {
            toggle(.tool)
        } else {
            model.tool = t
        }
    }

    private func chipTap(_ s: ColorSlot) {
        if model.slot == s {
            toggle(.color)
        } else {
            model.slot = s
        }
    }

    // MARK: 浮動面板

    @ViewBuilder
    private func floatingPanel(_ p: Panel) -> some View {
        ScrollView {
            VStack(alignment: .leading) {
                switch p {
                case .tool:
                    switch model.tool {
                    case .brush: BrushPanel(model: model, eraser: false)
                    case .eraser: BrushPanel(model: model, eraser: true)
                    case .bucket: FillPanel(model: model)
                    case .blend: BlendPanel(model: model)
                    case .picker: PickerPanel()
                    }
                case .color:
                    ColorPanel(model: model)
                case .layers:
                    LayerPanel(model: model)
                case .settings:
                    SettingsPanel(model: model)
                case .room:
                    if let r = model.room { RoomPanel(room: r, model: model) }
                }
            }
            .padding(16)
        }
        .frame(maxHeight: 560)
        .fixedSize(horizontal: false, vertical: true)
        .silverFrame(radius: 22)
    }

    // MARK: 匯出

    private func renderPNG(_ done: @escaping (Data?, UIImage?) -> Void) {
        guard let img = model.exportImage() else { done(nil, nil); return }
        model.busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let d = img.pngData()
            DispatchQueue.main.async {
                model.busy = false
                done(d, img)
            }
        }
    }

    private func exportToPhotos() {
        renderPNG { data, img in
            guard let data = data, let img = img else { model.showToast("無法輸出畫布"); return }
            // 以 PNG 資料重新建立圖片，確保存進相簿的是 PNG
            let out = UIImage(data: data) ?? img
            saver.done = { ok in model.showToast(ok ? "已存入相簿" : "無法存入相簿，請到設定允許存取相簿") }
            saver.save(out)
        }
    }

    private func exportToFiles() {
        renderPNG { data, _ in
            guard let data = data else { model.showToast("無法輸出畫布"); return }
            exportDoc = PNGDocument(data: data)
            showFileExporter = true
        }
    }
}

/// 上方列的連線狀態
struct RoomChip: View {
    @ObservedObject var room: Room
    let active: Bool
    let action: () -> Void

    private var text: String {
        if room.peers.count > 1 { return "\(room.peers.count + 1) 人" }
        if let p = room.peers.first { return p.name }
        switch room.phase {
        case .waiting: return room.role == .host ? "等待加入" : "等待中"
        case .searching: return "尋找中"
        case .connecting: return "連線中"
        case .closed: return "已中斷"
        case .failed: return "無法連線"
        default: return "房間"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if !room.peers.isEmpty {
                    HStack(spacing: -10) {
                        ForEach(Array(room.peers.prefix(3))) { p in
                            AvatarView(avatar: p.avatar, frame: p.frame, size: 28)
                        }
                    }
                } else {
                    DIcon(kind: room.kind.icon, size: 20, color: Theme.silverLight)
                }
                Text(text)
                    .font(Theme.label(14))
                    .foregroundColor(Theme.fg)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(active ? Theme.panelHigh : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.silver.opacity(active ? 0.9 : 0.4), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}


/// 房主：有人想加入時，在畫面上方跳出的同意／拒絕卡片
struct JoinRequestOverlay: View {
    @ObservedObject var room: Room

    var body: some View {
        VStack {
            if let r = room.requests.first {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        AvatarView(avatar: r.info.avatar, frame: r.info.frame, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.info.name).font(Theme.title(18)).foregroundColor(Theme.fg).lineLimit(1)
                            Text(room.requests.count > 1 ? "想加入房間（還有 \(room.requests.count - 1) 位等待）" : "想加入房間")
                                .font(Theme.body(13)).foregroundColor(Theme.fgDim)
                        }
                        Spacer()
                    }
                    HStack(spacing: 10) {
                        Button { room.deny(r.link) } label: { Text("拒絕") }
                            .buttonStyle(SilverButtonStyle())
                        Button { room.deny(r.link, block: true) } label: { Text("封鎖") }
                            .buttonStyle(SilverButtonStyle())
                        Button { room.approve(r.link) } label: { Text("同意") }
                            .buttonStyle(SilverButtonStyle(filled: true))
                    }
                }
                .padding(16)
                .frame(maxWidth: 420)
                .silverFrame(radius: 20)
                .padding(.top, 76)
                .transition(.opacity)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .animation(.easeOut(duration: 0.15), value: room.requests.count)
    }
}
