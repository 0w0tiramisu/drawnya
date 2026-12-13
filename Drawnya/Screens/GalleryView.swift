import SwiftUI
import UniformTypeIdentifiers

/// 主頁面的畫布清單
struct GalleryView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: CanvasStore

    @State private var renaming: CanvasMeta? = nil
    @State private var deleting: CanvasMeta? = nil
    @State private var importing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let m = app.model, m.room != nil {
                    LiveCanvasCard(model: m, room: m.room!)
                }
                HStack {
                    Text("我的畫布").font(Theme.title(20)).foregroundColor(Theme.fg)
                    Text("\(store.items.count)").font(Theme.label(15)).foregroundColor(Theme.fgDim)
                    Spacer()
                    Button { importing = true } label: {
                        HStack(spacing: 8) {
                            DIcon(kind: .download, size: 20, color: Theme.fg)
                            Text("匯入").font(Theme.label(15)).foregroundColor(Theme.fg)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .silverFrame(radius: 14)
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 14)], spacing: 14) {
                    newCard
                    ForEach(store.items.filter { $0.id != app.model?.meta.id || app.model?.room == nil }) { m in
                        card(m)
                    }
                }
            }
            .padding(20)
        }
        .sheet(item: $renaming) { m in
            RenameSheet(meta: m, store: store)
        }
        .alert("刪除這張畫布？", isPresented: Binding<Bool>(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } })) {
            Button("刪除", role: .destructive) {
                if let m = deleting { store.delete(m.id) }
                deleting = nil
            }
            Button("取消", role: .cancel) { deleting = nil }
        } message: {
            Text("刪除後無法復原。")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType.nya, UTType.data]) { result in
            if case .success(let url) = result {
                let scoped = url.startAccessingSecurityScopedResource()
                let data = try? Data(contentsOf: url)
                if scoped { url.stopAccessingSecurityScopedResource() }
                if let d = data {
                    store.importData(d) { ok in
                        if !ok { app.errorText = "這不是 Drawnya 畫布檔（.nya）" }
                    }
                } else {
                    app.errorText = "無法讀取這個檔案"
                }
            }
        }
    }

    private var newCard: some View {
        Button { app.guardLive { app.go(.solo) } } label: {
            VStack(spacing: 10) {
                DIcon(kind: .plus, size: 34, color: Theme.silverLight)
                Text("新增畫布").font(Theme.label(15)).foregroundColor(Theme.fg)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 176)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.panel.opacity(0.6)))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.silver.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func card(_ m: CanvasMeta) -> some View {
        Button { app.guardLive { app.openSaved(m) } } label: {
            VStack(alignment: .leading, spacing: 8) {
                ThumbView(store: store, meta: m)
                    .frame(height: 104)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panelHigh))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(m.name).font(Theme.label(15)).foregroundColor(Theme.fg).lineLimit(1)
                Text("\(m.width) × \(m.height)  ·  \(dateText(m.modified))")
                    .font(Theme.body(12)).foregroundColor(Theme.fgDim).lineLimit(1)
            }
            .padding(10)
            .frame(height: 176, alignment: .top)
            .silverFrame(radius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Menu {
                Button("重新命名") { renaming = m }
                ShareLink(item: store.fileURL(m.id)) { Text("匯出 .nya") }
                Button("刪除", role: .destructive) { deleting = m }
            } label: {
                DIcon(kind: .more, size: 22, color: Theme.fg)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Theme.panel.opacity(0.85)).frame(width: 34, height: 34))
                    .contentShape(Rectangle())
            }
            .padding(2)
        }
    }

    private func dateText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: d)
    }
}

struct ThumbView: View {
    @ObservedObject var store: CanvasStore
    let meta: CanvasMeta
    @State private var image: UIImage? = nil

    var body: some View {
        ZStack {
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .padding(6)
            } else {
                DIcon(kind: .image, size: 28, color: Theme.fgDim)
            }
        }
        .onAppear { image = store.thumbnail(meta.id) }
        .onChange(of: meta.modified) { _ in image = store.thumbnail(meta.id) }
    }
}

struct RenameSheet: View {
    let meta: CanvasMeta
    @ObservedObject var store: CanvasStore
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("重新命名").font(Theme.title(20)).foregroundColor(Theme.fg)
            TextField("", text: $text)
                .font(Theme.title(18))
                .foregroundColor(Theme.fg)
                .padding(.horizontal, 14)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.panelHigh))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.silver.opacity(0.6), lineWidth: 1))
                .onChange(of: text) { v in
                    if v.count > 40 { text = String(v.prefix(40)) }
                }
            HStack(spacing: 12) {
                Button { dismiss() } label: { Text("取消") }
                    .buttonStyle(SilverButtonStyle())
                Button {
                    store.rename(meta.id, to: text)
                    dismiss()
                } label: { Text("完成") }
                    .buttonStyle(SilverButtonStyle(filled: true))
            }
        }
        .padding(24)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.ink.ignoresSafeArea())
        .onAppear { text = meta.name }
        .presentationDetents([.height(270)])
    }
}


/// 主頁面最上方：還在連線中的畫布
struct LiveCanvasCard: View {
    @EnvironmentObject var app: AppState
    let model: CanvasModel
    @ObservedObject var room: Room
    @State private var confirmEnd = false

    private var statusText: String {
        let n = room.peers.count + 1
        switch room.phase {
        case .waiting: return "等待成員加入"
        case .searching, .connecting: return "連線中"
        case .awaitingApproval: return "等待房主同意"
        case .connected: return "連線中　\(n) / \(Room.maxMembers) 人"
        default: return "連線已中斷"
        }
    }

    private func thumb() -> UIImage? {
        let w = model.doc.width, h = model.doc.height
        let s = 260.0 / Double(max(w, h))
        let tw = max(2, Int(Double(w) * s)), th = max(2, Int(Double(h) * s))
        guard let cg = model.doc.compositeImage(scaledTo: (tw, th)) else { return nil }
        return UIImage(cgImage: cg)
    }

    var body: some View {
        HStack(spacing: 14) {
            Button { app.resumeLive() } label: {
                HStack(spacing: 14) {
                    TimelineView(.periodic(from: .now, by: 3)) { _ in
                        ZStack {
                            if let img = thumb() {
                                Image(uiImage: img).resizable().scaledToFit().padding(6)
                            } else {
                                DIcon(kind: .image, size: 28, color: Theme.fgDim)
                            }
                        }
                    }
                    .frame(width: 110, height: 84)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panelHigh))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            DIcon(kind: room.kind.icon, size: 18, color: Theme.silverLight)
                            Text(statusText).font(Theme.label(14)).foregroundColor(Theme.silverLight)
                        }
                        Text(model.meta.name).font(Theme.title(18)).foregroundColor(Theme.fg).lineLimit(1)
                        Text("點一下回到畫布").font(Theme.body(12)).foregroundColor(Theme.fgDim)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { confirmEnd = true } label: {
                DIcon(kind: .leave, size: 22, color: Theme.fg)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Theme.panel.opacity(0.85)).frame(width: 38, height: 38))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .silverFrame(radius: 18)
        .alert("中斷連線？", isPresented: $confirmEnd) {
            Button("中斷連線", role: .destructive) { app.endLive() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("會離開這個房間，畫布已儲存在下方的清單。")
        }
        .onAppear { if !room.isLive { app.endLive() } }
        .onChange(of: room.phase) { _ in
            if !room.isLive { app.endLive() }
        }
    }
}
