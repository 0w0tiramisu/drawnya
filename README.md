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

- 房間最多 5 人：房主與最多 4 位加入者。所有人連到房主，由房主轉送筆劃；每位成員有自己的頭像指標和復原／重做。
- 在連線畫布按左上角的主頁按鈕可選「保持連線」，連線會留在背景，主頁面最上方會顯示連線中的畫布，點一下回到畫布；想離開時按卡片右側的離開鈕。
- 房間代碼預設隱藏，可在房間面板用眼睛按鈕顯示。房主可設定「加入前需要我同意」（預設開啟），有人要加入時畫面上方會跳出同意／拒絕／封鎖的卡片。
- 藍芽：近距離連線（MultipeerConnectivity）。
- 網路：同一個 Wi‑Fi、區域網路或個人熱點內連線。
- 房主建立房間後會顯示 6 位數代碼，加入者輸入相同代碼。

## 畫布檔案

- 畫布自動儲存在 App 內，返回主頁面或切到背景時都會存檔。
- 格式是 `.nya`（JSON，內含所有圖層的 PNG 與名稱、不透明度等資訊）。
- 主頁面可匯入、匯出 `.nya`。

## 手勢

兩指點一下：復原。三指點一下：重做。可在設定或畫布的設定面板開關。

## 專案結構

- `Drawnya/Engine`：圖層像素、筆刷、油漆桶、復原
- `Drawnya/Net`：訊息、藍芽與網路傳輸、房間
- `Drawnya/Canvas`：畫布模型與 UIKit 畫布
- `Drawnya/Store`：畫布存檔（.nya）與清單
- `Drawnya/Screens`：各畫面、選色器、面板
- `tools/make_icon.py`：以程式繪製 App 圖示

## 工具

- 筆刷／橡皮擦：尺寸、透明度、抖動修正、消除邊緣鋸齒、感應筆壓。
- 抖動修正：依移動速度調整，移動越快修正越多、越慢修正越少，再乘上「修正強度」。
- 油漆桶：顏色誤差值、封閉間隙、透明度。
- 色彩混合：模糊筆刷、毛筆混合筆刷（沿筆劃方向帶出顏色與鬃毛紋路）。
- 吸色器：按住畫布顯示取色圈，放開後顏色放進目前選取的顏色格。

## 網際網路連線（兩邊在不同網路）

手機在不同網路時無法直接連到對方，需要一台公開的中繼伺服器轉送資料。`server/` 資料夾就是這台伺服器（Node.js，不存任何資料，只轉送）。

部署到 Render（免費方案）：
1. 把整個 repo 推到你的 GitHub。
2. 到 render.com 註冊，選 New → Blueprint，選這個 repo，它會讀取根目錄的 `render.yaml` 自動建立服務。
3. 部署完成後會得到網址，例如 `drawnya-relay.onrender.com`。
4. 在 App 的「設定 → 網際網路連線」填入這個網址（房主和加入者都要填同一個）。
5. 建立或加入房間時，連線方式選「網際網路」，使用 6 位數代碼。

說明：
- 免費方案閒置一段時間會休眠，第一次連線可能要等約一分鐘。
- 資料經過 wss 加密連到伺服器，但伺服器本身看得到轉送的內容，請使用自己部署的伺服器。
- 伺服器也能放在其他地方（任何能跑 Node.js 18 以上並支援 WebSocket 的主機），啟動指令是 `cd server && npm install && node server.js`。
