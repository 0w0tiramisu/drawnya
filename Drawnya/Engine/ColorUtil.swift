import SwiftUI
import UIKit

struct RGB8: Codable, Equatable {
    var r: UInt8
    var g: UInt8
    var b: UInt8

    var color: Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }
    var uiColor: UIColor { UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1) }
    var hex: String { String(format: "#%02X%02X%02X", Int(r), Int(g), Int(b)) }

    static let black = RGB8(r: 0, g: 0, b: 0)
    static let white = RGB8(r: 255, g: 255, b: 255)
}

struct HSL: Equatable {
    var h: Double   // 0..360
    var s: Double   // 0..100
    var l: Double   // 0..100
}

func hslToRGB(_ hsl: HSL) -> RGB8 {
    let s = hsl.s / 100
    let l = hsl.l / 100
    let a = s * min(l, 1 - l)
    func f(_ n: Double) -> UInt8 {
        let k = fmod(n + hsl.h / 30, 12)
        let v = l - a * max(-1, min(min(k - 3, 9 - k), 1))
        return UInt8(max(0, min(255, (v * 255).rounded())))
    }
    return RGB8(r: f(0), g: f(8), b: f(4))
}

func rgbToHSL(_ c: RGB8) -> HSL {
    let r = Double(c.r) / 255
    let g = Double(c.g) / 255
    let b = Double(c.b) / 255
    let mx = max(r, max(g, b))
    let mn = min(r, min(g, b))
    let d = mx - mn
    let l = (mx + mn) / 2
    var h = 0.0
    var s = 0.0
    if d > 0 {
        s = d / (1 - abs(2 * l - 1))
        if mx == r {
            h = fmod((g - b) / d, 6)
        } else if mx == g {
            h = (b - r) / d + 2
        } else {
            h = (r - g) / d + 4
        }
        h = fmod(h * 60 + 360, 360)
    }
    return HSL(h: h, s: s * 100, l: l * 100)
}

/// 顏色快捷欄：顏色 1、顏色 2，以及固定不變的透明色。
enum ColorSlot: Int, CaseIterable {
    case first = 0, second = 1, clear = 2
}
