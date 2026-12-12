#!/usr/bin/env python3
"""用程式畫出 App 圖示（不使用任何外部圖片）。用法：make_icon.py 輸出.png"""
import sys
from PIL import Image, ImageDraw

S = 4096          # 繪製尺寸（之後縮小到 1024 做平滑）
U = S / 1000.0    # 以 1000 為單位的座標

BG_TOP = (58, 58, 60)
BG_BOT = (36, 36, 38)
SILVER = (204, 204, 209)
SILVER_LIGHT = (238, 238, 242)
SILVER_DARK = (128, 128, 136)


def P(x, y):
    return (x * U, y * U)


def cubic(p0, p1, p2, p3, n=48):
    pts = []
    for i in range(n + 1):
        t = i / n
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t ** 2
        d = t ** 3
        pts.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0],
                    a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return pts


def main(out):
    img = Image.new("RGB", (S, S), BG_BOT)
    px = ImageDraw.Draw(img)
    # 背景：上亮下暗的直向漸層
    for y in range(S):
        t = y / (S - 1)
        c = tuple(int(BG_TOP[i] * (1 - t) + BG_BOT[i] * t) for i in range(3))
        px.line([(0, y), (S, y)], fill=c)

    # 單層細銀框
    px.rounded_rectangle([90 * U, 90 * U, 910 * U, 910 * U], radius=170 * U, outline=SILVER, width=int(6 * U))

    # 筆尖：左側輪廓，右側鏡射（上窄、肩部外擴、向下收成尖端）
    left = []
    left += cubic((452, 236), (440, 300), (352, 330), (326, 430), 40)             # 頸部外擴成肩
    left += cubic((326, 430), (312, 490), (362, 560), (410, 630), 40)[1:]          # 肩部內收
    left += cubic((410, 630), (448, 690), (480, 748), (500, 812), 40)[1:]          # 筆尖
    right = [(1000 - x, y) for (x, y) in reversed(left)]
    outline = left + right
    px.polygon([P(x, y) for x, y in outline], fill=SILVER)

    # 左半亮面
    half = left + [(500, 812), (500, 236)]
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(layer).polygon([P(x, y) for x, y in half], fill=SILVER_LIGHT + (110,))
    img.paste(layer, (0, 0), layer)
    px = ImageDraw.Draw(img)

    # 縫線與圓孔
    px.line([P(500, 512), P(500, 812)], fill=BG_BOT, width=int(9 * U))
    px.ellipse([P(500 - 28, 470 - 28), P(500 + 28, 470 + 28)], fill=BG_BOT)
    # 頸部橫帶
    px.line([P(430, 300), P(570, 300)], fill=SILVER_DARK, width=int(6 * U))

    img = img.resize((1024, 1024), Image.LANCZOS)
    img.save(out, "PNG")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "icon-1024.png")
