# 浮窗翻譯（FloatingTranslate）

iOS 原生 App：用 ReplayKit 螢幕廣播擷取當前畫面，Vision OCR 辨識日文／韓文／英文，
翻譯成繁體中文後原位覆蓋回畫面，再用 Picture-in-Picture（PiP）浮窗浮在其他 App
（例如 Kakao T）上面即時顯示。

> iOS 不允許任何第三方 App 在別的 App 上面畫自訂浮球，PiP 浮窗是系統允許的最接近做法：
> 浮窗是方形的、可拖曳縮放、約 1–2 秒延遲，廣播期間狀態列會顯示錄影指示。

## 架構

| 元件 | 說明 |
|---|---|
| 主 App（SwiftUI） | 廣播啟動按鈕、PiP 浮窗（`AVPictureInPictureController` + `AVSampleBufferDisplayLayer`）、輪詢新幀做 OCR／翻譯／原位覆蓋繪製 |
| Broadcast Extension | `RPBroadcastSampleHandler`，每約 0.9 秒擷取一幀、縮放至寬 720px、JPEG 原子寫入 App Group 共享容器 `latest.jpg` |
| OCR | Vision `VNRecognizeTextRequest`（ja-JP、ko-KR、en-US，accurate） |
| 翻譯 | MyMemory 免費 API（`api.mymemory.translated.net`），逐塊偵測語言（假名=日、諺文=韓、拉丁=英）翻成 zh-TW，含快取；失敗保留原文 |
| 專案生成 | XcodeGen（`project.yml`），不手寫 pbxproj |
| CI | GitHub Actions 在 macOS runner 上產生未簽名 IPA，不需要自己的 Mac |

Bundle ID：主 App `com.floatingtranslate.app`、廣播擴充 `com.floatingtranslate.app.broadcast`，
App Group `group.com.floatingtranslate.app`。

---

## 安裝路徑（沒有 Mac 的做法）

### 第一步：用 GitHub Actions 產出 IPA（免費，不用 Mac）

1. 註冊／登入 [GitHub](https://github.com)（手機瀏覽器也可以操作，電腦比較方便）。
2. 建一個新的 repository（private 也可以），把本專案所有檔案推上去
   （包含 `.github/workflows/build-ipa.yml`；用網頁上傳時注意 `.github` 是隱藏資料夾，
   建議用 Git 指令或 GitHub Desktop 上傳，確保 workflow 檔案有一起上去）。
3. 推上去後，GitHub 會自動跑 Actions「Build unsigned IPA」；
   也可以到 repo 的 **Actions** 分頁手動按 **Run workflow**。
4. 跑完後在該次 run 的頁面下方下載 artifact
   **FloatingTranslate-unsigned-ipa**，解壓後得到 `FloatingTranslate-unsigned.ipa`。
5. 把 IPA 傳到 iPhone（AirDrop、iCloud Drive、檔案 App 都可以）。

### 第二步：用 SideStore 在手機上簽名安裝

IPA 是未簽名的，必須用你自己的 Apple ID 簽名才能裝。推薦 SideStore：
簽名與續簽都在手機上完成（首次設定需要一台電腦，Windows 或 Mac 都可以，之後不用）。

1. 只從官方來源下載：[sidestore.io](https://sidestore.io)，
   安裝文件在 [docs.sidestore.io](https://docs.sidestore.io)。不要用來路不明的鏡像站。
2. 依官方文件做首次設定：電腦上用官方安裝工具（iloader）接 USB 把 SideStore 裝到 iPhone、
   在 iPhone「設定 → 一般 → VPN 與裝置管理」信任你的 Apple ID、
   iOS 16 以上再到「設定 → 隱私權與安全性 → 開發者模式」開啟開發者模式、
   安裝並連接 LocalDevVPN、在 SideStore 登入同一個 Apple ID 並先續簽 SideStore 本身。
3. 在 SideStore 的 **My Apps** 點 **＋**，選剛下載的 `FloatingTranslate-unsigned.ipa` 安裝。
4. **Apple ID 密碼只在 SideStore／iLoader 官方流程裡輸入，不要給任何人、不要填在其他網站。**
   擔心的話可以用一個次要 Apple ID 專門簽名。

替代方案：[AltStore](https://altstore.io)（官方站）也可以裝 IPA，但每次續簽需要電腦開著
AltServer 且與手機同 Wi-Fi；SideStore 首次設定後可在手機上自己續簽，比較省事。

### 免費 Apple ID 的限制（重要）

- 簽名 **7 天到期**，到期 App 打不開；到期前開 SideStore（連著 Wi-Fi 與 LocalDevVPN）
  點 App 旁的天數即可在手機上續簽，不用電腦。
- 免費帳號同時最多裝 **3 個**自簽 App（包含 SideStore 本身），一週最多 10 個不同 App ID。
- **App Group 注意事項**：本 App 靠 App Group 共享容器在廣播擴充與主 App 之間傳畫面。
  免費簽名工具可能會改寫或移除 App Group entitlement；如果打開 App 看到
  「讀不到 App Group 共享容器」的警告、或廣播後浮窗一直沒畫面，就是這個問題。
  解法：換付費 Apple Developer 帳號（US$99/年）簽名，或確認 SideStore 版本支援 App Group 改寫。
  這是免費簽名最常見的卡點，先有心理準備。

---

## 首次使用

1. 打開「浮窗翻譯」。
2. **步驟 1**：點廣播圖示 → 選「浮窗翻譯」→ **開始廣播**。
3. **步驟 2**：點「開啟翻譯浮窗」，浮窗會浮出來。
4. 切換到 Kakao T，浮窗浮在上面即時顯示繁中原位對齊翻譯；可拖曳位置、捏合縮放。
5. 用完：回 App 點「停止浮窗」，並從控制中心／狀態列停止螢幕廣播。

## 已知限制

- 浮窗是方形 PiP，不是圓球；這是 iOS 系統限制，任何第三方 App 都一樣。
- 約 1–2 秒延遲（廣播節流 0.9 秒／幀 + OCR + 翻譯 API）。
- 廣播期間狀態列有錄影指示；部分 App（銀行、影音 DRM）會擋螢幕擷取，畫面會是黑的。
- MyMemory 免費額度有限（匿名約每日 1,000 字等級），額度用完時譯文會保留原文；
  已加翻譯快取，畫面不變的文字不會重複消耗額度。
- OCR 對小字、廣告花字可能辨識錯誤；純漢字標籤以日文翻譯，中文介面可能被誤翻。
- 畫面只在本機 OCR，辨識出的文字會送到 MyMemory 翻譯；不要在顯示密碼、驗證碼的畫面開廣播翻譯。
- 免費簽名 7 天到期與 App Group 問題見上節。

## 本機開發（有 Mac 時）

```bash
brew install xcodegen
xcodegen generate
open FloatingTranslate.xcodeproj
```

在 Xcode 選你的 Team 簽名、接 iPhone 執行即可。最低 iOS 16。
