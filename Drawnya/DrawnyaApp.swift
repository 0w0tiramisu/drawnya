import SwiftUI
import UIKit
import Combine

enum Screen {
    case home, solo, host, join, settings, profile, privacy, canvas
}

final class AppState: ObservableObject {
    let profile = ProfileStore()
    let blocks = BlockStore()
    let store = CanvasStore()

    @Published var screen: Screen = .home
    @Published var model: CanvasModel? = nil
    @Published var saving = false
    @Published var loading = false
    @Published var errorText: String? = nil
    @Published var backTarget: Screen = .home
    /// 等使用者確認「會中斷連線」之後才執行的動作
    @Published var pendingSwitch: (() -> Void)? = nil

    private var bag = Set<AnyCancellable>()

    init() {
        // 內層的資料有變動時（例如移除頭像），讓使用 app 的畫面一起重新整理
        profile.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
        blocks.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
        store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
    }

    func go(_ s: Screen, back: Screen = .home) {
        backTarget = back
        screen = s
    }

    /// 還在連線中的畫布（回到主頁面後仍保持連線）
    var liveModel: CanvasModel? {
        guard let m = model, let r = m.room, r.isLive else { return nil }
        return m
    }

    /// 要開啟其他畫布之前，如果還連著房間，先確認會中斷連線
    func guardLive(_ action: @escaping () -> Void) {
        if liveModel != nil { pendingSwitch = action } else { action() }
    }

    /// 結束目前的連線並儲存畫布
    func endLive() {
        guard let m = model else { return }
        m.shutdown()
        store.save(doc: m.doc, meta: m.meta)
        model = nil
    }

    func resumeLive() {
        if model != nil { screen = .canvas }
    }

    func openCanvas(_ m: CanvasModel) {
        if let old = model, old !== m { endLive() }
        model = m
        screen = .canvas
    }

    /// 新增畫布（獨自或建立連線房間）
    func createCanvas(width: Int, height: Int, room: Room?) {
        let doc = Doc(width: width, height: height, withDefaults: true)
        let meta = store.makeMeta(width: width, height: height, name: store.nextName())
        let m = CanvasModel(doc: doc, room: room, meta: meta)
        room?.start()
        store.save(doc: doc, meta: meta)
        openCanvas(m)
    }

    /// 加入別人的房間之後，把收到的畫布也存一份
    func openGuestCanvas(doc: Doc, room: Room) {
        let meta = store.makeMeta(width: doc.width, height: doc.height, name: store.nextName(prefix: "連線畫布"))
        let m = CanvasModel(doc: doc, room: room, meta: meta)
        store.save(doc: doc, meta: meta)
        openCanvas(m)
    }

    func openSaved(_ meta: CanvasMeta) {
        if loading { return }
        loading = true
        store.load(id: meta.id) { [weak self] doc, m in
            guard let self = self else { return }
            self.loading = false
            if let doc = doc, let m = m {
                self.openCanvas(CanvasModel(doc: doc, room: nil, meta: m))
            } else {
                self.errorText = "無法開啟這張畫布"
            }
        }
    }

    /// 從畫布返回主頁面：先自動儲存
    func leaveCanvas(disconnect: Bool = false) {
        guard let m = model else {
            screen = .home
            return
        }
        if !disconnect, let r = m.room, r.isLive {
            // 保持連線：只儲存，畫布留在背景繼續同步
            saving = true
            store.save(doc: m.doc, meta: m.meta) { [weak self] in
                self?.saving = false
                self?.screen = .home
            }
            return
        }
        m.shutdown()
        saving = true
        store.save(doc: m.doc, meta: m.meta) { [weak self] in
            self?.saving = false
            self?.model = nil
            self?.screen = .home
        }
    }

    /// 切到背景時自動儲存
    func autosave() {
        guard !saving, let m = model else { return }
        var task = UIBackgroundTaskIdentifier.invalid
        task = UIApplication.shared.beginBackgroundTask {
            UIApplication.shared.endBackgroundTask(task)
        }
        store.save(doc: m.doc, meta: m.meta) {
            UIApplication.shared.endBackgroundTask(task)
        }
    }
}

@main
struct DrawnyaApp: App {
    @StateObject private var app = AppState()
    @StateObject private var prefs = Prefs.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(prefs)
                .preferredColorScheme(prefs.theme == .white ? .light : .dark)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var prefs: Prefs
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
            Group {
                switch app.screen {
                case .home:
                    HomeView()
                case .solo:
                    SetupView(host: false)
                case .host:
                    SetupView(host: true)
                case .join:
                    JoinView()
                case .settings:
                    SettingsView()
                case .profile:
                    ProfileView()
                case .privacy:
                    PrivacyView()
                case .canvas:
                    if let m = app.model { CanvasScreen(model: m) } else { HomeView() }
                }
            }
            if app.saving || app.loading {
                Color.black.opacity(0.45).ignoresSafeArea()
                VStack(spacing: 14) {
                    ProgressView().tint(Theme.silverLight).scaleEffect(1.3)
                    Text(app.saving ? "儲存中" : "開啟中").font(Theme.label(16)).foregroundColor(Theme.fg)
                }
                .padding(28)
                .silverFrame(radius: 20)
            }
        }
        .id(prefs.theme)
        .onChange(of: scenePhase) { phase in
            if phase != .active { app.autosave() }
        }
        .alert("要中斷目前的連線嗎？", isPresented: Binding<Bool>(
            get: { app.pendingSwitch != nil },
            set: { if !$0 { app.pendingSwitch = nil } })) {
            Button("中斷連線並繼續", role: .destructive) {
                let a = app.pendingSwitch
                app.pendingSwitch = nil
                app.endLive()
                a?()
            }
            Button("取消", role: .cancel) { app.pendingSwitch = nil }
        } message: {
            Text("你還連在一個房間裡，繼續的話會離開那個房間（畫布會先儲存）。")
        }
        .alert("無法完成", isPresented: Binding<Bool>(
            get: { app.errorText != nil },
            set: { if !$0 { app.errorText = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(app.errorText ?? "")
        }
    }
}

/// 頁面外殼：標題列＋內容
struct PageShell<Content: View>: View {
    @EnvironmentObject var app: AppState
    let title: String
    var back: Screen? = nil
    var onBack: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                IconButton(kind: .chevronLeft, size: 48) {
                    if let f = onBack { f() } else { app.go(back ?? app.backTarget) }
                }
                Text(title).font(Theme.title(24)).foregroundColor(Theme.fg)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 10)
            Ornament().padding(.horizontal, 20)
            ScrollView {
                content()
                    .frame(maxWidth: 560)
                    .padding(20)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
