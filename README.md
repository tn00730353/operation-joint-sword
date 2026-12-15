# Operation: Joint Sword

虛構情境 3D 互動原型（Android WebView + Three.js r160）。

- 開場：多台虛構新聞頻道蒙太奇 → 國家級警報 → 無黑畫面推鏡進入雨夜港口
- 場景、貼圖與音效全部由程式即時生成（Canvas / GLSL / Web Audio），不使用外部圖片、模型或音檔
- 啟動時需要網路，以從 unpkg 載入 Three.js 0.160.0
- 會向系統要求裝置支援的最高刷新率（120 / 144 / 165 Hz）
- 城市街道、車流與上百名撐傘行人；空襲時人群會奔向避難所
- 遊戲玩法：選擇陸軍、海軍或空軍 → 在「戰術高空偵查」點選共軍目標下達戰略 → 回合制交戰，遭攻擊時依軍種選擇應對方式 → 擊退三波共軍
- 播報語音使用預錄的主播式人聲：把 `voice-kit/voice-lines.csv` 列的台詞錄好，用 `voice-kit/process_voice.sh` 處理成電視播報音色，放進 `app/src/main/assets/voice/`。缺少的語音只顯示字幕

## 編譯

推送到 `main` 後，GitHub Actions（`.github/workflows/build-apk.yml`）會用 Gradle 8.5 執行 `assembleDebug`，
Debug APK 會出現在該次 workflow run 的 Artifacts：`operation-joint-sword-debug-apk`。

本專案所有新聞台名稱、內容與情境皆為虛構。
