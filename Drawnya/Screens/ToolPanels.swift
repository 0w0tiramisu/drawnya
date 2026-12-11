import SwiftUI
import UniformTypeIdentifiers

// MARK: 筆刷／橡皮擦

struct BrushPanel: View {
    @ObservedObject var model: CanvasModel
    let eraser: Bool

    private var settings: Binding<BrushSettings> { eraser ? $model.eraser : $model.brush }

    private func field<T>(_ kp: WritableKeyPath<BrushSettings, T>) -> Binding<T> {
        Binding<T>(
            get: { settings.wrappedValue[keyPath: kp] },
            set: { settings.wrappedValue[keyPath: kp] = $0 }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PanelTitle(text: eraser ? "橡皮擦" : "筆刷")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(BrushKind.allCases, id: \.self) { kind in
                    let on = settings.wrappedValue.kind == kind
                    Button { settings.wrappedValue.kind = kind } label: {
                        Text(kind.title)
                            .font(Theme.label(14))
                            .foregroundColor(on ? Theme.ink : Theme.parchment)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.ink))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(Theme.gold.opacity(on ? 0.9 : 0.4), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            GoldSlider(title: "尺寸", value: field(\.size), range: 1...300,
                       format: { "\(Int($0.rounded())) px" })
            GoldSlider(title: "透明度", value: field(\.opacity), range: 0.01...1,
                       format: { "\(Int(($0 * 100).rounded()))%" })
            GoldToggle(title: "抖動修正", isOn: field(\.smoothing))
            if settings.wrappedValue.smoothing {
                GoldSlider(title: "修正強度", value: field(\.smoothStrength), range: 0...1,
                           format: { "\(Int(($0 * 100).rounded()))%" })
            }
            GoldToggle(title: "消除邊緣鋸齒", isOn: field(\.antialias))
            GoldToggle(title: "感應筆壓", isOn: field(\.pressure))
        }
    }
}

// MARK: 油漆桶

struct FillPanel: View {
    @ObservedObject var model: CanvasModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PanelTitle(text: "油漆桶")
            GoldSlider(title: "顏色誤差值", value: $model.fill.tolerance, range: 0...100,
                       format: { "\(Int($0.rounded()))%" })
            GoldSlider(title: "封閉間隙", value: $model.fill.gap, range: 0...20,
                       format: { "\(Int($0.rounded())) px" })
            GoldSlider(title: "透明度", value: $model.fill.opacity, range: 1...100,
                       format: { "\(Int($0.rounded()))%" })
            VStack(alignment: .leading, spacing: 6) {
                Text("取樣").font(Theme.label(14)).foregroundColor(Theme.parchment)
                GoldSegments(items: [(false, "目前圖層"), (true, "全部圖層")], selection: $model.fill.sampleAll)
            }
        }
    }
}

// MARK: 顏色

struct CheckerSwatch: View {
    var size: CGFloat = 38
    var body: some View {
        Canvas { ctx, sz in
            let n = 4
            let cell = sz.width / CGFloat(n)
            for j in 0..<n {
                for i in 0..<n {
                    let c: Color = (i + j) % 2 == 0 ? Color(white: 0.93) : Color(white: 0.72)
                    ctx.fill(Path(CGRect(x: CGFloat(i) * cell, y: CGFloat(j) * cell, width: cell, height: cell)), with: .color(c))
                }
            }
        }
        .frame(width: size, height: size)
    }
}

struct ColorChip: View {
    let fill: RGB8?        // nil = 透明色
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if let f = fill {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(f.color)
                } else {
                    CheckerSwatch(size: 38).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Path { p in
                        p.move(to: CGPoint(x: 7, y: 31))
                        p.addLine(to: CGPoint(x: 31, y: 7))
                    }
                    .stroke(Color.red.opacity(0.8), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .frame(width: 38, height: 38)
                }
            }
            .frame(width: 38, height: 38)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? Theme.goldLight : Theme.gold.opacity(0.4), lineWidth: selected ? 2.5 : 1)
            )
            .padding(3)
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(selected ? Theme.gold.opacity(0.55) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct ColorPanel: View {
    @ObservedObject var model: CanvasModel

    private var title: String {
        switch model.slot {
        case .first: return "顏色 1"
        case .second: return "顏色 2"
        case .clear: return "透明色"
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                PanelTitle(text: title)
                Spacer()
                if model.slot != .clear {
                    Text(model.currentColor.hex)
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.goldLight)
                }
            }
            if model.slot == .clear {
                VStack(spacing: 10) {
                    CheckerSwatch(size: 96).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
                    Text("透明色固定不變，用它畫會擦除，填色會清空區域。")
                        .font(Theme.body(13))
                        .foregroundColor(Theme.parchmentDim)
                        .multilineTextAlignment(.center)
                }
                .padding(.vertical, 8)
            } else {
                ColorWatchView(color: model.colorBinding(), size: 210)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: 圖層

struct LayerRow: View {
    @ObservedObject var model: CanvasModel
    let layer: Layer
    @State private var thumb: UIImage? = nil

    private var selected: Bool { model.activeID == layer.id }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                CheckerSwatch(size: 46)
                if let t = thumb { Image(uiImage: t).resizable().scaledToFit() }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.gold.opacity(0.5), lineWidth: 1))

            VStack(alignment: .leading, spacing: 6) {
                if selected {
                    TextField("圖層名稱", text: Binding<String>(
                        get: { layer.name },
                        set: { model.updateLayer(layer.id, name: $0) }))
                        .font(Theme.label(14))
                        .foregroundColor(Theme.parchment)
                        .textFieldStyle(.plain)
                    GoldSlider(title: "不透明度",
                               value: Binding<Double>(
                                get: { Double(layer.opacity) },
                                set: { model.updateLayer(layer.id, opacity: Float($0)) }),
                               range: 0...1,
                               format: { "\(Int(($0 * 100).rounded()))%" },
                               onEnd: { model.commitLayerProps(layer.id) })
                } else {
                    Text(layer.name).font(Theme.label(14)).foregroundColor(Theme.parchment).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button {
                model.updateLayer(layer.id, visible: !layer.visible)
            } label: {
                DIcon(kind: layer.visible ? .eye : .eyeOff, size: 22,
                      color: layer.visible ? Theme.goldLight : Theme.parchmentDim)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(selected ? Theme.panelHigh : Theme.ink))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
            .strokeBorder(selected ? Theme.goldLight : Theme.gold.opacity(0.25), lineWidth: selected ? 1.6 : 1))
        .contentShape(Rectangle())
        .onTapGesture { model.setActive(layer.id) }
        .onAppear { reload() }
        .onChange(of: model.thumbTick) { _ in reload() }
    }

    private func reload() { thumb = layer.thumbnail(maxSide: 96) }
}

struct LayerPanel: View {
    @ObservedObject var model: CanvasModel
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PanelTitle(text: "圖層")
                Spacer()
                IconButton(kind: .plus, size: 36) { model.addLayer() }
                IconButton(kind: .copy, size: 36) { model.duplicateLayer(model.activeID) }
                IconButton(kind: .trash, size: 36) { confirmDelete = true }
            }
            HStack(spacing: 8) {
                IconButton(kind: .chevronUp, size: 34) { model.moveLayer(model.activeID, by: 1) }
                IconButton(kind: .chevronDown, size: 34) { model.moveLayer(model.activeID, by: -1) }
                Spacer()
                Text("共 \(model.doc.layers.count) 層").font(Theme.body(13)).foregroundColor(Theme.parchmentDim)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(model.doc.layers.reversed(), id: \.id) { l in
                        LayerRow(model: model, layer: l)
                    }
                }
            }
            .frame(maxHeight: 360)
        }
        .alert("刪除這個圖層？", isPresented: $confirmDelete) {
            Button("刪除", role: .destructive) { model.deleteLayer(model.activeID) }
            Button("取消", role: .cancel) {}
        }
    }
}

// MARK: 設定

struct SettingsPanel: View {
    @ObservedObject var model: CanvasModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PanelTitle(text: "畫圖感應")
            GoldSegments(items: [(InputMode.finger, "手指"), (InputMode.pencil, "觸控筆")],
                         selection: $model.inputMode)
            Ornament()
            Button { model.canvasView?.fitToScreen() } label: { Text("畫布符合畫面") }
                .buttonStyle(GoldButtonStyle(compact: true))
        }
    }
}

// MARK: 房間

struct RoomPanel: View {
    @ObservedObject var room: Room
    @ObservedObject var model: CanvasModel
    @State private var confirmBlock = false

    private var statusText: String {
        switch room.phase {
        case .idle: return "尚未連線"
        case .waiting: return "等待對方加入"
        case .searching: return "尋找房間中"
        case .connecting: return "連線中"
        case .connected: return "已連線"
        case .closed: return "連線已中斷"
        case .failed(let m): return m
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                PanelTitle(text: "房間")
                Spacer()
                DIcon(kind: room.kind.icon, size: 20, color: Theme.goldLight)
                Text(room.kind.title).font(Theme.label(14)).foregroundColor(Theme.goldLight)
            }
            if room.role == .host {
                VStack(spacing: 4) {
                    Text("房間代碼").font(Theme.body(13)).foregroundColor(Theme.parchmentDim)
                    Text(room.code)
                        .font(.system(size: 34, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.goldLight)
                        .tracking(4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.ink))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.gold.opacity(0.5), lineWidth: 1))
            }
            Text(statusText).font(Theme.label(14)).foregroundColor(Theme.parchment)
            if let p = room.peer {
                Ornament()
                HStack(spacing: 12) {
                    AvatarView(avatar: p.avatar, frame: p.frame, size: 52)
                    Text(p.name).font(Theme.title(17)).foregroundColor(Theme.parchment).lineLimit(1)
                    Spacer()
                }
                Button { confirmBlock = true } label: {
                    HStack(spacing: 8) {
                        DIcon(kind: .ban, size: 18, color: Theme.parchment)
                        Text("封鎖對方")
                    }
                }
                .buttonStyle(GoldButtonStyle(compact: true))
            }
        }
        .alert("封鎖這位使用者？", isPresented: $confirmBlock) {
            Button("封鎖", role: .destructive) { room.blockPeer() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("封鎖後會立刻中斷連線，對方的裝置之後也無法與你連線。可以在封鎖名單解除。")
        }
    }
}

// MARK: 匯出

struct PNGDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.png] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

final class PhotoSaver: NSObject {
    var done: ((Bool) -> Void)?

    func save(_ image: UIImage) {
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(finished(_:error:context:)), nil)
    }

    @objc private func finished(_ image: UIImage, error: NSError?, context: UnsafeRawPointer) {
        done?(error == nil)
    }
}
