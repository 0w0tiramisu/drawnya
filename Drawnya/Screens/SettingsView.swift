import SwiftUI
import PhotosUI

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var prefs: Prefs
    @State private var bgItem: PhotosPickerItem? = nil

    var body: some View {
        PageShell(title: "設定", back: .home) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 10) {
                    navRow(title: "個人設定", detail: app.profile.name) {
                        AvatarView(avatar: app.profile.avatar, frame: app.profile.frame, size: 36)
                    } action: { app.go(.profile, back: .settings) }
                    navRow(title: "隱私設定", detail: "封鎖名單") {
                        DIcon(kind: .lock, size: 26, color: Theme.fg).frame(width: 36, height: 36)
                    } action: { app.go(.privacy, back: .settings) }
                }

                section("外觀")
                VStack(alignment: .leading, spacing: 8) {
                    Text("介面色調").font(Theme.label(15)).foregroundColor(Theme.fg)
                    SilverSegments(items: ThemeMode.allCases.map { ($0, $0.title) }, selection: $prefs.theme)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("主頁面背景圖案").font(Theme.label(15)).foregroundColor(Theme.fg)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(BGPattern.allCases.filter { $0 != .image }, id: \.self) { p in
                            patternChip(p)
                        }
                        if prefs.bgImage != nil { patternChip(.image) }
                    }
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $bgItem, matching: .images) {
                            HStack(spacing: 8) {
                                DIcon(kind: .image, size: 20, color: Theme.ink)
                                Text("使用自己的圖片").font(Theme.label(15)).foregroundColor(Theme.ink)
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.silverGradient))
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        if prefs.bgImage != nil {
                            Button { prefs.setBGImage(nil) } label: { Text("移除圖片") }
                                .buttonStyle(SilverButtonStyle(compact: true))
                        }
                    }
                }

                section("手勢")
                VStack(spacing: 2) {
                    SilverToggle(title: "兩指點一下：復原", isOn: $prefs.tapUndo)
                    SilverToggle(title: "三指點一下：重做", isOn: $prefs.tapRedo)
                }

                section("網際網路連線")
                VStack(alignment: .leading, spacing: 8) {
                    Text("伺服器位址").font(Theme.label(14)).foregroundColor(Theme.fg)
                    TextField("例如 drawnya-relay.onrender.com", text: $prefs.relayURL)
                        .font(Theme.body(16))
                        .foregroundColor(Theme.fg)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.panelHigh))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.silver.opacity(0.6), lineWidth: 1))
                    Text("兩邊在不同網路時，透過這台伺服器連線。房主和加入者要填同一個位址。")
                        .font(Theme.body(13)).foregroundColor(Theme.fgDim)
                }
            }
        }
        .onChange(of: bgItem) { item in
            guard let item = item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                await MainActor.run {
                    if let d = data, let img = UIImage(data: d) { prefs.setBGImage(img) }
                    bgItem = nil
                }
            }
        }
    }

    private func section(_ t: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Ornament()
            Text(t).font(Theme.title(18)).foregroundColor(Theme.silverLight)
        }
    }

    private func navRow<Lead: View>(title: String, detail: String, @ViewBuilder lead: () -> Lead,
                                    action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                lead()
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.title(17)).foregroundColor(Theme.fg)
                    Text(detail).font(Theme.body(13)).foregroundColor(Theme.fgDim).lineLimit(1)
                }
                Spacer()
                DIcon(kind: .chevronLeft, size: 18, color: Theme.fgDim).rotationEffect(.degrees(180))
            }
            .padding(.horizontal, 14)
            .frame(height: 68)
            .silverFrame(radius: 16)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func patternChip(_ p: BGPattern) -> some View {
        let on = prefs.pattern == p
        return Button { prefs.pattern = p } label: {
            VStack(spacing: 6) {
                PatternBackground(pattern: p, image: prefs.bgImage)
                    .frame(height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(p.title).font(Theme.label(13)).foregroundColor(on ? Theme.ink : Theme.fg)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(on ? AnyShapeStyle(Theme.silverGradient) : AnyShapeStyle(Theme.panelHigh)))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Theme.silver.opacity(on ? 0.9 : 0.4), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
