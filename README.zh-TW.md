# RockShift

[English](README.md) | [简体中文](README.zh-CN.md)

RockShift 是桌面電腦操作助理。輸入任務後，它可以讀取應用程式視窗、操作控制項並回報結果。你可以設定自己的模型 API，也可以使用即時影片和決策模型進行操作審核。

這份檢出是經過修改的分支。一些舊的開發文件描述上游版本；使用前請核對程式碼和以下設定指南。

## 在 macOS 上安裝

目前的檢出支援 macOS 14 及以上版本。建置需要 Xcode、命令列工具、Node.js 20 或更新版本及 npm。

```sh
npm ci
native/build.sh --control --adhoc
app/build.sh --adhoc --worktree-service
native/install-control.sh
```

安裝指令碼使用 `sudo -n`，執行前需要該指令可用的管理員權限。桌面程式安裝在 `/Library/OpenSkydive` 並連結到「應用程式」，OpenSkydive Control 保存在使用者的 Application Support 資料夾中。更新和簽署說明請見 [macOS 控制助手](docs/macos-control-helper.md)。

如需在終端機使用指令，請在檢出目錄中執行 `npm link`。指令名稱為 `rockshift`；`openskydive` 保留為相容別名。現有程式識別碼、設定路徑和鑰匙圈名稱維持不變。

開啟程式後，依提示向 OpenSkydive Control 授予輔助使用和螢幕錄製權限。語音輸入需要麥克風權限。只更新桌面程式時會保留已登記的助手；更改助手可能需要重新授權。

## 設定模型

開啟「設定 > 模型」。在「供應商」中選擇或新增服務，填入基底 URL、模型 ID、座標格式和 API 金鑰。模型需要支援工具呼叫和截圖理解。macOS 程式可以將輸入的金鑰保存在鑰匙圈中，也可以從環境變數讀取。按「儲存並重新啟動服務」。

新設定包含 `local-qwen4` 本機預設，位址為 `http://127.0.0.1:8130/v1`。它需要另外執行相容的模型伺服器。要使用其他模型，請修改或新增供應商。API 供應商可能對請求和截圖收費。

使用即時影片時，在同一頁面開啟「即時影片」，選擇 Gemini Live 或 Doubao Seed-Realtime，填入模型和金鑰。模型 ID 可以自訂；自訂端點必須使用所選服務的協定。其他即時協定需要介接程式。即時影片會向所選供應商傳送視窗影像，可能產生費用。

## 決策模型與確認

在「決策模型」中開啟操作審核，選擇 TypeSafe Jev、Liquid AI d1 或自訂 System One 相容 API。依需要填入 URL、模型 ID 和金鑰。對於不明確的操作，RockShift 會向該供應商傳送任務指令、程式名稱和操作類型。任務指令本身可能包含私人資訊。

決策模型可以要求審核，不能授予權限，也不能保證發現所有風險操作。「審核每個操作」會要求確認內建規劃器的每個輸入操作。外部任務及審核範圍請見 [決策模型](docs/decision-models.md)。

## 使用

開啟命令列，輸入或說出任務，然後檢查結果。使用停止按鈕中斷任務。安裝的助手支援時，助理可以使用截圖和輔助使用資訊進行點按、輸入、視窗內拖曳、選擇原生選單項目和顯示暫時螢幕標記。確認提示支援 Tab 允許和 Esc 拒絕。模型描述可能不完整，請在允許前檢查操作。

快速模式使用較短提示、較小截圖、並行模型請求和較短等待。它可能增加 API 費用，也可能使小字更難辨認。詳見 [快速模式](docs/fast-mode.md)。

## 疑難排解

- 如果無法操作或查看視窗，請檢查助手在 macOS 系統設定中的輔助使用和螢幕錄製權限。
- 如果供應商沒有回應，請檢查 URL、模型 ID、金鑰和伺服器狀態。本機模型伺服器需要另外啟動。
- 如果即時模型失敗，請檢查所選協定、模型 ID 和憑證是否相符。
- 如果重新建置了助手，macOS 可能要求重新授權。詳見 [macOS 控制助手](docs/macos-control-helper.md)。
- 安全模式下由程式託管的服務需要每次啟動時產生的憑證。外部 MCP 用戶端需要另外整合。

設定細節請見 [自訂設定](docs/custom-setup.md)。開發文件位於 [docs](docs/)。

## 授權與署名

RockShift 原始碼可供使用。Zenith 有權授權的新貢獻使用 [MITNC Strict](LICENSE)；[上游 MIT 授權](LICENSES/OpenSkydive-MIT.txt)、先前授權與第三方授權繼續有效。詳見 [授權範圍](docs/license-scope.md) 和 [NOTICE](NOTICE.md)。 維護者代理政策見 [CLAUDE.md](CLAUDE.md)。
