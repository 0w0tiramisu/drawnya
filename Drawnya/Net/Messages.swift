import Foundation

struct Hello: Codable {
    var deviceID: String
    var name: String
    var avatar: Data?
    var frame: Data?
    var version: Int
}

/// 連線時雙方交換的所有訊息
enum Msg: Codable {
    case hello(Hello)
    case refused
    case bye
    case sync(DocSnapshot)
    case strokeBegin(StrokeHeader)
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
