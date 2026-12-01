# LumaRoll — Dazz 風格原生復古底片相機 (iOS)

一款以 **SwiftUI + AVFoundation + CoreImage + Metal** 打造的原生 iOS 復古底片相機，免訂閱、免廣告、純本機 GPU 即時濾鏡渲染，支援透過 GitHub Actions 雲端免費 macOS 自動編譯出可側載安裝的 `LumaRoll.ipa`。

## 核心特色

- **8 款經典復古機型**：
  - `CPM35` — 1994 經典 35mm 暖調柯達負片（琥珀高光、自然顆粒）
  - `CLASSIC U` — 1998 日系空氣青綠膠片（柔和富士青綠暗部、通透人像）
  - `D CLASSIC` — 1988 復古口袋傻瓜機（濃郁對比、懷舊金棕與預設漏光）
  - `CCD R` — 2004 千禧年 Y2K 數位卡片機（冷藍高光微綻、經典 CCD 質感）
  - `FXN R` — 電影 800T 霓虹夜拍捲（鎢絲燈冷調 + 路燈霓虹橘紅光暈 Halation）
  - `INST C` — 復古拍立得相紙（奶油柔霧發色 + 自動沖印經典米白厚相框與日期標記）
  - `HALF 35` — 真實 35mm 半格機（連拍 2 張自動拼成雙連幅底片並附帶齒孔邊號）
  - `GR MONO` — 街拍高反差黑白銀鹽（深黑高反差與粗獷顆粒）
- **即時 Metal GPU 觀景窗**：所見即所得，切換機型、漏光與顆粒感當下即時預覽，並支援點按對焦、EV 曝光微調、0.5×/1×/2× 鏡頭切換與前後鏡頭翻轉。
- **真實底片創意玩法**：石英發光日期戳印（今日 `'26` / 復古 `'98` / 關閉）、隨機暖色漏光、雙重曝光（附第一張半透明疊底預覽）、倒數自拍（3s / 10s）、機械快門音效與觸覺震動。
- **暗房底片捲與二次重沖**：內建暗房相簿，支援**長按對比未套濾鏡原圖**、隨時**換一款底片機型非破壞性重沖**、一鍵存到系統相簿與原生分享；亦支援**從 iPhone 相簿匯入舊照片**直接沖印。

## Windows 一鍵雲端編譯 `.ipa`

在 PowerShell 中執行：

```powershell
.\Build-IPA-Cloud.ps1
```

腳本會自動透過 GitHub REST API（免安裝 `git.exe`）上傳專案至您的 GitHub 帳號，觸發免費的 `macos-latest` Xcode 雲端編譯與 Ad-Hoc 簽名，完成後自動將 `LumaRoll.ipa` 下載到本資料夾。

## 安裝至 iPhone（側載方式）

取得 `LumaRoll.ipa` 後，可使用以下任一方式安裝：
1. **Sideloadly (Windows 最推薦)**：用 USB 連接 iPhone，拖入 `LumaRoll.ipa`，輸入 Apple ID 簽名安裝。
2. **AltStore / SideStore**：透過 AltServer 或 SideStore 直接安裝並定期自動續簽。
3. **TrollStore (巨魔)**：直接傳到 iPhone 用 TrollStore 永久免簽名安裝。
