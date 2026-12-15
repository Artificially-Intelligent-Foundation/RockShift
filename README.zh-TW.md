<p align="center"><img src="design/icon/OpenSkydive-1024.png" width="128" height="128" alt="OpenSkydive 圖示"></p>

<p align="center"><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <b>繁體中文</b></p>

# OpenSkydive

**讓任何 AI agent 都能快速操作電腦。** agent 每個意圖只需一次 MCP 呼叫，等待在本機完成，所有操作都在背景進行。
視覺模型由你選擇：本機模型、開放權重模型或串流模型都可以。

多數 computer-use agent 每個動作都要花一輪模型呼叫：截圖、思考、點擊，再截圖。OpenSkydive 把這個迴圈留在你的電腦上。
agent 一次送出完整計畫，例如「點這三個按鈕，然後等顯示器出現 56」。OpenSkydive 在本機執行計畫並逐步檢查：
讀取輔助使用（Accessibility）文字、比對畫面雜湊，或詢問一個本機小型視覺模型。最後只回傳一次結果，附上耗時和最終狀態。

> OpenSkydive 是獨立的開源專案，與 OpenAI 沒有任何隸屬、背書或關聯關係。詳見 [NOTICE.md](NOTICE.md)。

## 產品功能

- **一個意圖一次呼叫。** 只有 `observe` 和 `act` 兩個 MCP 工具。一次 `act` 呼叫就能帶上完整計畫：
  點擊、按鍵、輸入、捲動、拖曳、繪圖和等待。
- **本機等待。** 每一步都在你的電腦上檢查：讀取輔助使用文字、比對畫面雜湊，或詢問本機小型視覺模型，不必每次點擊都往返一次模型。
- **視覺模型自由選擇。** 任何支援影像輸入的 OpenAI 相容端點皆可：本機 Qwen4、Ollama、LM Studio、vLLM、llama.cpp
  或雲端閘道。開啟串流輸出後，座標一出來就立即點擊。
- **內建 macOS 執行器。** 只需要「輔助使用」和「螢幕錄製」兩項權限，不需要 ChatGPT 或 Codex 應用程式、帳號或登入。
- **macOS 應用程式（預覽版）。** 選單列與 Dock、權限引導、設定和指令列（預設 Ctrl+Space）。可以用中文或英文輸入或說出指令；
  Ctrl+Option+Esc 隨時停止。
- **內建 agent。** 指令列在本機或開放模型上執行自己的規劃器，即時串流顯示進度；送一則新訊息即可改變方向，也可隨時停止。
- **預設安全。** 服務只監聽 `127.0.0.1`，agent 端點拒絕來自瀏覽器的請求。瀏覽器、密碼管理器和終端機永遠不會被授權控制。
  設定 `OPENSKYDIVE_TOKEN` 可要求 Bearer 權杖。

## 功能特色

### 背景模式（預設）

agent 在你視窗後方的應用程式裡工作，你繼續在自己的視窗裡打字。OpenSkydive 只擷取一個應用程式視窗，而不是整個螢幕；
它透過輔助使用樹點擊和輸入，並只向該應用程式傳送指標事件，所以你的滑鼠游標和前景應用程式都不會動。
每一次 MCP 呼叫（`observe`、`act`）和每一次內建 agent 執行都從背景模式開始。

### 主動模式（前景，按需開啟）

只要你用文字要求把某個應用程式切到前景（「把計算機切到前景」、“bring Calculator to the front”），
agent 就會把它帶到前面（必要時先啟動），讓你看清每一步。agent 從不自行切換：未經要求的切換會被拒絕，工作留在背景。
送一則新訊息即可重新規劃，按停止鍵即可結束。兩種模式下都有一個游標夥伴帶著說明滑到每一步的目標位置，你真正的滑鼠游標始終不動。

### 多 agent 接入

任何 MCP 用戶端都可以透過 HTTP（`http://127.0.0.1:18790/mcp`）或 stdio（`openskydive mcp`）接入。
已有 9 個用戶端完成端對端驗證，見[支援的平台](#支援的平台)。多個 agent 可以同時工作：

- 所有請求共用一個佇列，一次只執行一個介面操作，agent 之間不會搶同一個視窗。
- 每個 agent 在螢幕上都有自己的游標，並標註名稱。
- 「設定 → Connected agents」列出每個用戶端的呼叫次數、失敗次數和最近一次呼叫。
- 指令列可以把決策交給已接入的 agent，例如一個 Claude Code 工作階段（[說明](docs/clients/claude-code-channel.md)）；
  沒有接入 agent 時由內建規劃器接手。

## 支援的平台

| 作業系統 | 狀態 |
|---|---|
| macOS | 已可用：服務、MCP 端點、原生執行器；選單列應用程式和指令列為預覽版 |
| Linux | 規劃中，使用同一套執行器介面（`src/executor/`） |

| Agent | 類型 | 狀態 |
|---|---|---|
| Claude Code | 終端機 agent | 已驗證 2026-12-15，含基準測試 |
| DeepSeek Harness（`dsh`） | 終端機 agent | 已驗證 2026-12-15 |
| WorkBuddy | 桌面應用程式 | 已驗證 2026-12-15 |
| 豆包工作 / Doubao | 桌面應用程式 | 已驗證 2026-12-15 |
| Grok Bot | 桌面應用程式（雲端 agent） | 已驗證 2026-12-15 |
| OpenCode | 開源終端機 agent | 已驗證 2026-12-16 |
| Oh My Pi（`omp`） | 開源終端機 agent | 已驗證 2026-12-16 |
| OpenClaw | 開源 agent | 已驗證 2026-12-16 |
| Hermes Agent | 開源 agent | 已驗證 2026-12-16 |
| Codex CLI、Grok CLI、Antigravity | 終端機 agent、agent IDE | 標準 MCP 設定 |
| 其他任何 MCP 用戶端 | HTTP 或 stdio | 開放協定 |

各用戶端的設定方法見[接入 agent](#接入-agent)。

## 實測數據（macOS，M5 Ultra，2026-12-15）

| 項目 | 結果 |
|---|---|
| 無介面 Claude，同一個純像素任務（各 4 次） | 與逐步 computer use 相比，中位數 3 輪 vs 7 輪，$0.17 vs $0.43，19.6 s vs 22.9 s |
| 本機定位（oMLX 上的 Qwen4-35B-A3B，20 個按鈕） | 20/20 命中；串流中位數 557 ms，非串流 692 ms |
| 經應用程式服務執行的 AX 計畫（按鍵 + 輸入 + 等待） | 約 1 s |
| 內建 agent 透過 `POST /agent` 操作計算機（各 10 次，顯示結果獨立核對） | 本機 Qwen4 9/10，中位數 5.0 s，4 輪；Google 閘道上的 Gemma 4 26B 10/10，中位數 19.9 s；Gemini Live（即時，選用）10/10，中位數 2.9 s，2 輪；三者的改向和停止全部通過 |
| 多目標定位，同一畫面 6 個按鈕 | 單次呼叫 1143 ms，平行 1302 ms，循序 2103 ms；30/30 一致 |

## 快速開始

```sh
git clone <本儲存庫> && cd OpenSkydive && npm install
npm link                                # 把 `openskydive` 指令加入 PATH
node bin/openskydive.js doctor          # 檢查執行器和視覺模型是否可用
node bin/openskydive.js serve           # 啟動應用程式服務 http://127.0.0.1:18790/mcp
node test/e2e-http.js                   # 在計算機上做端對端檢查（macOS）
```

## 接入 agent

| Agent | 註冊方式 |
|---|---|
| Claude Code | `claude mcp add --transport http openskydive http://127.0.0.1:18790/mcp` |
| Codex CLI | `~/.codex/config.toml`：`[mcp_servers.openskydive]`，`url = "http://127.0.0.1:18790/mcp"` |
| Grok CLI | `~/.grok/config.toml`：`[mcp_servers.openskydive]`，`url = "http://127.0.0.1:18790/mcp"` |
| Antigravity | `~/.gemini/config/mcp_config.json`：`"openskydive": {"url": "http://127.0.0.1:18790/mcp"}` |
| DeepSeek Harness（`dsh`） | `~/.dsh/cordis.patch.yml`：新增 `@deepseek-ai/dsh-mcp-client` 項目，`transport: streamable-http`，`url: http://127.0.0.1:18790/mcp`（[說明](docs/clients/deepseek-harness.md)） |
| OpenCode | `~/.config/opencode/opencode.json`：`mcp.servers.openskydive`，`"type": "remote"`，`"url": "http://127.0.0.1:18790/mcp"`（[說明](docs/clients/opencode.md)） |
| Oh My Pi（`omp`） | `~/.omp/agent/mcp.json`：`"openskydive": {"type": "http", "url": "http://127.0.0.1:18790/mcp"}`（[說明](docs/clients/oh-my-pi.md)） |
| OpenClaw | `openclaw mcp add openskydive --url http://127.0.0.1:18790/mcp --transport streamable-http`（[說明](docs/clients/openclaw.md)） |
| Hermes Agent | `~/.hermes/config.yaml`：`mcp_servers.openskydive`，`url: "http://127.0.0.1:18790/mcp"`，標頭 `X-OpenSkydive-Client: hermes-agent`（[說明](docs/clients/hermes-agent.md)） |
| WorkBuddy（桌面） | `~/.workbuddy-ai/mcp.json`：`"openskydive": {"type": "http", "url": "http://127.0.0.1:18790/mcp"}`，然後在 Custom connectors 中選擇 Trust（[說明](docs/clients/workbuddy.md)） |
| 豆包工作 / Doubao（桌面） | 插件 · 技能 → 添加 → 新建自定义连接器：HTTP，`http://127.0.0.1:18790/mcp`（[說明](docs/clients/doubao.md)） |
| Grok Bot（桌面） | 沒有本機連接器（它的連接器執行在 Grok 的伺服器上）；透過「Execution on this computer」用 curl 呼叫端點（[說明](docs/clients/grok-bot.md)） |
| 僅支援 stdio 的用戶端 | 指令 `node /path/to/OpenSkydive/bin/openskydive.js mcp` |

設定 `OPENSKYDIVE_TOKEN` 後，HTTP 端點要求 `Authorization: Bearer <token>`。

## 更多文件

模型設定、工具參數、內建 agent 的 HTTP API 與事件、agent 設定和多目標定位等完整參考，見英文版 [README.md](README.md)。

## 授權條款

MIT，見 [LICENSE](LICENSE)。
