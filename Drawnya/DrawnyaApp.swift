import SwiftUI

enum Screen {
    case home, solo, host, join, profile, blocks, canvas
}

final class AppState: ObservableObject {
    let profile = ProfileStore()
    let blocks = BlockStore()
    @Published var screen: Screen = .home
    @Published var model: CanvasModel? = nil

    func go(_ s: Screen) { screen = s }

    func openCanvas(_ m: CanvasModel) {
        model = m
        screen = .canvas
    }

    func leaveCanvas() {
        model?.shutdown()
        model = nil
        screen = .home
    }
}

@main
struct DrawnyaApp: App {
    @StateObject private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
            switch app.screen {
            case .home:
                HomeView()
            case .solo:
                SetupView(host: false)
            case .host:
                SetupView(host: true)
            case .join:
                JoinView()
            case .profile:
                ProfileView()
            case .blocks:
                BlockListView()
            case .canvas:
                if let m = app.model { CanvasScreen(model: m) } else { HomeView() }
            }
        }
    }
}

/// 帶金色邊框的頁面外殼：標題列＋內容
struct PageShell<Content: View>: View {
    @EnvironmentObject var app: AppState
    let title: String
    var back: Screen = .home
    var onBack: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                IconButton(kind: .chevronLeft, size: 42) {
                    if let f = onBack { f() } else { app.go(back) }
                }
                Text(title).font(Theme.title(24)).foregroundColor(Theme.goldLight)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 8)
            Ornament().padding(.horizontal, 20)
            ScrollView {
                content()
                    .frame(maxWidth: 560)
                    .padding(20)
                    .frame(maxWidth: .infinity)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Theme.gold.opacity(0.5), lineWidth: 1)
                .padding(6)
                .allowsHitTesting(false)
        )
    }
}
