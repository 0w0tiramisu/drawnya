import SwiftUI
import UIKit

enum ImageTools {
    /// 置中裁成正方形並縮放
    static func square(_ image: UIImage, side: CGFloat) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt)
        return r.image { _ in
            let w = image.size.width, h = image.size.height
            guard w > 0, h > 0 else { return }
            let s = max(side / w, side / h)
            let dw = w * s, dh = h * s
            image.draw(in: CGRect(x: (side - dw) / 2, y: (side - dh) / 2, width: dw, height: dh))
        }
    }
}

private struct ProfileFile: Codable {
    var deviceID: String
    var name: String
}

final class ProfileStore: ObservableObject {
    static let maxNameLength = 18

    let deviceID: String
    @Published private(set) var name: String
    @Published private(set) var avatar: UIImage?
    @Published private(set) var frame: UIImage?

    private let dir: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("Drawnya", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var loaded: ProfileFile? = nil
        if let d = try? Data(contentsOf: dir.appendingPathComponent("profile.json")) {
            loaded = try? JSONDecoder().decode(ProfileFile.self, from: d)
        }
        if let l = loaded {
            deviceID = l.deviceID
            name = l.name
        } else {
            deviceID = UUID().uuidString
            name = "畫師"
        }
        if let d = try? Data(contentsOf: dir.appendingPathComponent("avatar.png")) { avatar = UIImage(data: d) }
        if let d = try? Data(contentsOf: dir.appendingPathComponent("frame.png")) { frame = UIImage(data: d) }
        if loaded == nil { saveInfo() }
    }

    /// 名稱最多 18 個字（以字元計，任何符號都可以）
    static func clamp(_ s: String) -> String {
        String(s.prefix(maxNameLength))
    }

    func setName(_ s: String) {
        name = ProfileStore.clamp(s)
        saveInfo()
    }

    func setAvatar(_ img: UIImage?) {
        if let img = img {
            let sq = ImageTools.square(img, side: 256)
            avatar = sq
            try? sq.pngData()?.write(to: dir.appendingPathComponent("avatar.png"))
        } else {
            avatar = nil
            try? FileManager.default.removeItem(at: dir.appendingPathComponent("avatar.png"))
        }
    }

    func setFrame(_ img: UIImage?) {
        if let img = img {
            let sq = ImageTools.square(img, side: 256)
            frame = sq
            try? sq.pngData()?.write(to: dir.appendingPathComponent("frame.png"))
        } else {
            frame = nil
            try? FileManager.default.removeItem(at: dir.appendingPathComponent("frame.png"))
        }
    }

    private func saveInfo() {
        if let d = try? JSONEncoder().encode(ProfileFile(deviceID: deviceID, name: name)) {
            try? d.write(to: dir.appendingPathComponent("profile.json"))
        }
    }

    func makeHello() -> Hello {
        Hello(deviceID: deviceID, name: name, avatar: avatar?.pngData(), frame: frame?.pngData(), version: 1)
    }
}

struct BlockedPeer: Codable, Identifiable, Equatable {
    var id: String        // 對方的裝置代號
    var name: String
    var date: Date
}

final class BlockStore: ObservableObject {
    @Published private(set) var list: [BlockedPeer] = []
    private let key = "drawnya.blocked"

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let l = try? JSONDecoder().decode([BlockedPeer].self, from: d) {
            list = l
        }
    }

    func isBlocked(_ id: String) -> Bool { list.contains { $0.id == id } }

    func block(id: String, name: String) {
        if isBlocked(id) { return }
        list.append(BlockedPeer(id: id, name: name, date: Date()))
        save()
    }

    func unblock(id: String) {
        list.removeAll { $0.id == id }
        save()
    }

    private func save() {
        if let d = try? JSONEncoder().encode(list) { UserDefaults.standard.set(d, forKey: key) }
    }
}

/// 圓形頭像 + 圓形外框。沒有匯入外框時，用程式畫的金色細環。
struct AvatarView: View {
    var avatar: UIImage?
    var frame: UIImage?
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Circle().fill(Theme.panelHigh)
            if let a = avatar {
                Image(uiImage: a).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
            } else {
                DIcon(kind: .user, size: size * 0.5, color: Theme.parchmentDim)
            }
            if let f = frame {
                Image(uiImage: f).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
            } else {
                Circle().strokeBorder(Theme.goldGradient, lineWidth: max(2, size * 0.055))
                Circle().inset(by: max(3, size * 0.085)).strokeBorder(Theme.gold.opacity(0.4), lineWidth: 0.8)
            }
        }
        .frame(width: size, height: size)
    }
}

/// 轉成 UIKit 用的圓形頭像圖（連線游標用）
enum AvatarRender {
    static func image(avatar: UIImage?, frame: UIImage?, side: CGFloat) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 2
        fmt.opaque = false
        let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt)
        return r.image { ctx in
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            let c = ctx.cgContext
            c.saveGState()
            UIBezierPath(ovalIn: rect).addClip()
            UIColor(red: 0.16, green: 0.125, blue: 0.108, alpha: 1).setFill()
            c.fill(rect)
            if let a = avatar { a.draw(in: rect) }
            if let f = frame { f.draw(in: rect) }
            c.restoreGState()
            if frame == nil {
                let ring = UIBezierPath(ovalIn: rect.insetBy(dx: side * 0.03, dy: side * 0.03))
                ring.lineWidth = max(2, side * 0.06)
                UIColor(red: 0.808, green: 0.659, blue: 0.329, alpha: 1).setStroke()
                ring.stroke()
            }
        }
    }
}
