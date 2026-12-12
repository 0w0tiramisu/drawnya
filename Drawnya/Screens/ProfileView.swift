import SwiftUI
import PhotosUI

struct ProfileView: View {
    @EnvironmentObject var app: AppState
    @State private var draft: String = ""
    @State private var avatarItem: PhotosPickerItem? = nil
    @State private var frameItem: PhotosPickerItem? = nil

    var body: some View {
        PageShell(title: "個人設定") {
            VStack(spacing: 22) {
                AvatarView(avatar: app.profile.avatar, frame: app.profile.frame, size: 132)
                    .padding(.top, 6)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("名稱").font(Theme.title(18)).foregroundColor(Theme.fg)
                        Spacer()
                        Text("\(draft.count) / \(ProfileStore.maxNameLength)")
                            .font(Theme.label(14))
                            .foregroundColor(Theme.fgDim)
                    }
                    TextField("", text: $draft)
                        .font(Theme.title(20))
                        .foregroundColor(Theme.fg)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.panelHigh))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.silver.opacity(0.6), lineWidth: 1))
                        .onChange(of: draft) { v in
                            let c = ProfileStore.clamp(v)
                            if c != v { draft = c }
                            app.profile.setName(c)
                        }
                }

                Ornament()

                imageRow(title: "頭像", icon: .image, item: $avatarItem, hasImage: app.profile.avatar != nil) {
                    app.profile.setAvatar(nil)
                }
                imageRow(title: "頭像框", icon: .frame, item: $frameItem, hasImage: app.profile.frame != nil) {
                    app.profile.setFrame(nil)
                }
            }
        }
        .onAppear { draft = app.profile.name }
        .onChange(of: avatarItem) { item in load(item, isAvatar: true) }
        .onChange(of: frameItem) { item in load(item, isAvatar: false) }
    }

    private func imageRow(title: String, icon: DIconKind, item: Binding<PhotosPickerItem?>,
                          hasImage: Bool, remove: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            DIcon(kind: icon, size: 24, color: Theme.silverLight)
            Text(title).font(Theme.title(18)).foregroundColor(Theme.fg)
            Spacer()
            if hasImage {
                Button { remove() } label: { Text("移除") }
                    .buttonStyle(SilverButtonStyle(compact: true))
            }
            PhotosPicker(selection: item, matching: .images) {
                Text("匯入圖片")
                    .font(Theme.label(14))
                    .foregroundColor(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.silverGradient))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.silverLight.opacity(0.6), lineWidth: 1.2))
            }
            .buttonStyle(.plain)
        }
    }

    private func load(_ item: PhotosPickerItem?, isAvatar: Bool) {
        guard let item = item else { return }
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            await MainActor.run {
                if let d = data, let img = UIImage(data: d) {
                    if isAvatar { app.profile.setAvatar(img) } else { app.profile.setFrame(img) }
                }
                if isAvatar { avatarItem = nil } else { frameItem = nil }
            }
        }
    }
}

struct PrivacyView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        BlockListBody(store: app.blocks)
    }
}

private struct BlockListBody: View {
    @ObservedObject var store: BlockStore

    private func dateText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: d)
    }

    var body: some View {
        PageShell(title: "隱私設定") {
            VStack(alignment: .leading, spacing: 12) {
                Text("封鎖名單").font(Theme.title(18)).foregroundColor(Theme.silverLight)
                if store.list.isEmpty {
                    VStack(spacing: 12) {
                        DIcon(kind: .ban, size: 44, color: Theme.fgDim)
                        Text("沒有封鎖的使用者").font(Theme.body(16)).foregroundColor(Theme.fgDim)
                    }
                    .padding(.top, 50)
                } else {
                    ForEach(store.list) { p in
                        HStack(spacing: 12) {
                            DIcon(kind: .user, size: 26, color: Theme.fgDim)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(p.name).font(Theme.title(17)).foregroundColor(Theme.fg).lineLimit(1)
                                Text(dateText(p.date)).font(Theme.body(12)).foregroundColor(Theme.fgDim)
                            }
                            Spacer()
                            Button { store.unblock(id: p.id) } label: { Text("解除") }
                                .buttonStyle(SilverButtonStyle(compact: true))
                        }
                        .padding(12)
                        .silverFrame(radius: 16, inner: false)
                    }
                }
            }
        }
    }
}
