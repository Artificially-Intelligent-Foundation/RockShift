# RockShift settings, permissions and troubleshooting

<!-- updatedAt: 2026-12-19 -->

## Permissions and onboarding (macOS)
<!-- keywords: 权限,權限,辅助功能,輔助使用,录屏,錄影,屏幕录制,螢幕錄製,麦克风,麥克風,引导,引導,拖拽,拖曳,无法操作,無法操作,开了权限,開了權限,permission,accessibility,screen recording,microphone,onboarding,grant -->

In the separate-helper installation, grant OpenSkydive Control Accessibility and Screen Recording in macOS System Settings. Microphone access is needed for voice input. The permissions page can open the appropriate System Settings list.

If a permission was just granted and actions still fail, reopen the control helper. An app-only update preserves the enrolled helper. A helper update may require both grants again.

## Command bar, shortcuts and voice input
<!-- keywords: 命令栏,命令列,指令栏,指令列,快捷键,快捷鍵,热键,熱鍵,语音,語音,说话,說話,停止,打断,打斷,whisper,sensevoice,parakeet,词表,詞表,command bar,shortcut,hotkey,voice,speech,stop,steer,dictation -->

- **Open / close command bar:** `Ctrl+Space` on macOS, `Ctrl+Alt+Space` on Windows (defaults; customizable in Settings → Shortcuts).
  Clicking the Dock icon also toggles the command bar.
- **Voice input:** tap Left Control anywhere to start speaking, or hold Left Control while speaking
  (customizable in Settings). RockShift supports local voice models (Whisper, SenseVoice, Parakeet)
  downloadable directly in Settings → Voice, plus editable voice vocabulary replacements and optional
  rewrite before sending.
- **Steer or stop a run:** type or speak a new message while a task runs to steer it immediately;
  press `Ctrl+Option+Esc` (default) to stop a run at any time.

## Models, vision and deciding agents
<!-- keywords: 模型,视觉,視覺,本地模型,gemini,live,视频流,視訊串流,ollama,lm studio,qwen,claude,antigravity,decider,model,vision,planner,provider,api key,streaming -->

Configure a compatible provider, model ID, coordinate convention and key in Settings > Model. A local provider needs its own model server. Gemini Live and Doubao Seed-Realtime can send window frames to the selected provider. Usage charges may apply.

The optional decision provider receives the task instruction, app name and action type for ambiguous actions. It can request confirmation and cannot grant permission. Review each action requires approval for every built-in planner input.

## In-place settings and interface language
<!-- keywords: 设置,設定,语言,語言,中文,英文,简体,簡體,繁体,繁體,放大,缩小,縮小,输入框,輸入框,程序坞,程式塢,settings,language,resize,bar size,dock,in-place -->

RockShift ships in **English**, **简体中文** and **繁體中文**. You can adjust settings either in
Settings (`openskydive://settings`) or by telling the command bar directly:
- **Open settings:** ask "open RockShift settings" / "打开设置".
- **Change language, Dock icon or voice options in place:** e.g. "把 RockShift 的语言换成中文"
  or "follow system language". On macOS, interface language updates immediately without relaunching;
  on Windows, restart from the tray icon to apply a new language.
- **Resize the command bar:** e.g. "把这个输入框变大/变小一点".

## Is RockShift free? Plans, credits and top-ups
<!-- keywords: 免费,免費,收费,收費,付费,付費,要钱,要錢,不是免费,不是免費,价格,價格,多少钱,多少錢,套餐,方案,充值,儲值,额度,額度,积分,點數,试用,試用,本地模型,托管模型,託管模型,订阅,訂閱,free,is it free,price,pricing,cost,plan,plans,credits,top up,top-up,trial,hosted model,local model,subscription,quota,limit -->

The project is distributed under the MIT License. A model server running on your own machine can be used without a hosted model account. Your chosen API, live video, voice, or decision provider may charge for usage. This checkout does not include a hosted account or credit top-up service.

## Platforms and safety defaults
<!-- keywords: 平台,windows,win,macos,mac,linux,安全,浏览器,瀏覽器,终端,終端,密码,密碼,隐私,隱私,platform,safety,security,blocked,browser,terminal,password manager,localhost -->

- **macOS:** native service, MCP endpoint, `OpenSkydiveNative.app` executor, menu-bar app and
  command bar.
- **Windows 11:** desktop app, service, MCP endpoint and Rust `native-win/` executor; classic Win32,
  Explorer and XAML apps run in the background, while Chromium/Electron apps report `needs-focus`.
  Command-bar decider uses Antigravity (`openskydive antigravity`).
- **Linux:** planned behind the same executor interface.
- **Safety defaults:**
  - The local service listens only on `127.0.0.1:18790` and refuses browser `Origin` requests.
  - `OPENSKYDIVE_TOKEN` optionally requires a bearer token.
  - Browsers, password managers and terminals are never approved for automated control by default.

## Troubleshooting and `openskydive doctor`
<!-- keywords: 排查,故障,报错,報錯,错误,錯誤,不能用,没反应,沒反應,不工作,诊断,診斷,doctor,troubleshoot,error,not working,fix,support,客服 -->

Check that OpenSkydive Control has Accessibility and Screen Recording access. Check the configured provider URL, model, key and server status. `openskydive doctor` reports service and backend status. Live providers require the selected protocol and valid credentials.
