# Drawnya

繪茶。iOS / iPadOS 繪圖 App，可側載。

## 取得 IPA

1. 把整個資料夾推上 GitHub（分支 `main`）。
2. 到 Actions 分頁，執行「建置 IPA」（推送時會自動執行）。
3. 完成後在該次執行頁面下載 `Drawnya-ipa`，解壓得到 `Drawnya.ipa`。
4. 用 AltStore、Sideloadly 或 TrollStore 安裝（IPA 未簽章，由側載工具簽章）。

推送 `v1.0.0` 這類標籤時，IPA 會另外附在 Releases。建置失敗時，Actions 會附上 `xcodebuild-log`。

## 本機建置

```
brew install xcodegen
python3 -m venv .venv && .venv/bin/pip install pillow
.venv/bin/python tools/make_icon.py Drawnya/Assets.xcassets/AppIcon.appiconset/icon-1024.png
xcodegen generate
open Drawnya.xcodeproj
```

## 連線

- 房間最多兩人：房主與一位加入者。
- 藍芽：近距離連線（MultipeerConnectivity）。
- 網路：同一個 Wi‑Fi、區域網路或個人熱點內連線。
- 房主建立房間後會顯示 6 位數代碼，加入者輸入相同代碼。

## 專案結構

- `Drawnya/Engine`：圖層像素、筆刷、油漆桶、復原
- `Drawnya/Net`：訊息、藍芽與網路傳輸、房間
- `Drawnya/Canvas`：畫布模型與 UIKit 畫布
- `Drawnya/Screens`：各畫面、選色器、面板
- `tools/make_icon.py`：以程式繪製 App 圖示
