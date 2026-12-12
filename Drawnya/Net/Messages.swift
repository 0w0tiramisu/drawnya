import Foundation

struct Hello: Codable {
    var deviceID: String
    var name: String
    var avatar: Data?
    var frame: Data?
    var version: Int
}

/// 實際在線路上傳送的封包：標明是誰送出的，房主可以原封不動轉給其他人
struct Packet: Codable {
    var from: String
    var msg: Msg
}

/// 連線時所有人交換的訊息
enum Msg: Codable {
    case hello(Hello)
    case refused
    case full
    case pending      // 房主：已收到你的請求，等待同意
    case approved
    case denied
    case bye
    case peerJoined(Hello)
    case peerLeft(deviceID: String)
    case sync(DocSnapshot)
    case strokeBegin(StrokeHeader)
    case blendBegin(BlendHeader)
    case strokePoints(id: String, pts: [Float])
    case strokeEnd(id: String)
    case fill(id: String, params: FillParams)
    case undo(id: String)
    case redo(id: String)
    case layerAdd(id: String, name: String, index: Int)
    case layerDelete(id: String)
    case layerDuplicate(src: String, id: String)
    case layerMove(id: String, index: Int)
    case layerProps(id: String, name: String, visible: Bool, opacity: Float)
    case cursor(x: Float, y: Float, visible: Bool)
}

func codeTag(_ code: String) -> String {
    var h: UInt32 = 5381
    for u in ("drawnya:" + code).utf8 { h = (h &* 33) &+ UInt32(u) }
    return String(h, radix: 16)
}

func makeRoomCode() -> String {
    String(format: "%06d", Int.random(in: 0...999_999))
}
