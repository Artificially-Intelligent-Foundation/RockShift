# Onboarding video script (macOS and Windows)

Script for the first-run onboarding video. Every scene answers a problem users reported under the three
OpenSkydive posts on Douyin (open-source launch, five pointers, Windows launch), 218 comments read on
2026-12-18. The voiceover lines are the video's spoken Chinese copy; scene directions are English.

## 1. What users got stuck on

Counts are comments that raise the problem (one comment can raise two). Wording is paraphrased; no user is
named.

| # | Problem | Comments | Typical wording | Scene that answers it |
|---|---|---|---|---|
| P1 | Does it run on Windows / where is the Windows build | 24 | "只支持 Mac 吗", "win 出来了吗" | A, B-win |
| P2 | Where to download, is this the real repo | 14 | "开源地址在哪", "Github 上 136⭐ 那个吗" | A |
| P3 | Windows installer blocked (unsigned) | 4 | "没签名装不了", "有一步绕不过去", "装了也不行" | B-win |
| P4 | Installed, then cannot open or it crashes | 5 | "配置了就崩溃", "模型没额度后再也打不开了", "折腾 2 小时没用上" | C, D3 |
| P5 | Installed, but what next / how to set up | 9 | "安装好了，需要怎么设置吗", "怎么试用", "用不明白" | C, D |
| P6 | Which model, how to add or edit a provider / third-party API | 12 | "配哪个模型好", "provider 怎么编辑", "DeepSeek 1214 支持吗" | D2 |
| P7 | Voice recognition wrong, cannot switch, Windows speech error | 7 | "语音识别都是错的", "语音模型无法切换", "windows speech unavailable" | D1 |
| P8 | Slow, laggy, wrong order of steps | 11 | "太慢了", "思考 2 分钟没找到网页", "逻辑顺序混乱" | D2, E |
| P9 | System requirements (Intel Mac on macOS 13, Linux, "do I have to change OS") | 5 | "inter 芯片最多到 13", "换系统全部没了吗" | A |
| P10 | Cost and token burn | 10 | "token 爆炸吧", "贵嘛" | D2 |

Out of scope for this video (product backlog, not onboarding): game control, Chrome foreground on Windows,
200 % display scaling filling the context, comparisons with Skydive and Freefall.

## 2. Recording rules

1. Two takes, same structure: macOS (Apple silicon, macOS 14 or later) and Windows 11. Record each on a clean
   machine or user account that has never installed OpenSkydive, so every prompt appears as a new user sees it.
2. Show real screens only. No sped-up footage without an on-screen "2×" label (users asked "为什么要倍速").
3. Each scene ends on a visible result (the app in Applications, a green permission row, a transcript, a
   drawing). A scene with no visible result is re-shot.
4. Subtitles in Simplified Chinese; UI stays in the language the machine ships with.
5. Target length: 3 to 4 minutes per platform; chapters A to E as video chapters.

## 3. Scenes

### A. From the website to the download (P1, P2, P9) · about 25 s

| Shot | On screen | Voiceover |
|---|---|---|
| A1 | Browser, type `openskydive.bot`, home page loads. The site follows the browser language: a Chinese browser opens `/zh-CN/` (or `/zh-TW/`) by itself; the language menu at the top right switches by hand and is remembered. Record in a fresh browser profile (or clear localStorage `lang`) so the automatic switch shows | 「OpenSkydive 只有一个官网：openskydive.bot。页面会按你的浏览器语言自动显示中文，右上角也可以手动切换。」 |
| A2 | The site puts the visitor's system first (Windows: 「下载 Windows 版」 is the dark button, with 「Windows 10 或 11 · 按用户安装，无需管理员权限」 under it); click it. The button points at `openskydive.bot/download/OpenSkydive-Setup.exe` (Mac: `/download/OpenSkydive.dmg`), which sends mainland China visitors to our CDN and everyone else to GitHub Releases. Windows/Chrome: no browser warning (87.5 MB) | 「点下载，网站会自动给你对应系统的安装包，直接从官网下就行，中国大陆也能高速下载。」 |
| A3 | Overlay card added in the edit (not on the site): macOS 14+, Apple silicon or Intel; Windows 10 19041+ / 11, installs per user without administrator rights; Linux planned. The site shows the same facts in one line under the button: Mac 「macOS 14 或更高版本 · 已签名并通过 Apple 公证」, Windows 「Windows 10 或 11 · 按用户安装，无需管理员权限」 | 「Mac 需要 macOS 14 以上；Windows 10、11 都行，不用管理员权限，不用换系统，原来的软件都不受影响。Linux 还在做。」 |
| A4 | GitHub repo `Mars-CRM-Agent/OpenSkydive`, Releases page (the site keeps a link to it as a fallback download) | 「它是开源的，源码在 GitHub 的 Mars-CRM-Agent/OpenSkydive；官网下载不了的时候，Releases 里也能下。」 |

### B-mac. Install on macOS (P4) · about 20 s

| Shot | On screen | Voiceover |
|---|---|---|
| B1 | Open the DMG, drag OpenSkydive into Applications | 「打开 dmg，把 OpenSkydive 拖进"应用程序"。」 |
| B2 | Open it from Applications. macOS still shows its standard "downloaded from the Internet, are you sure you want to open it?" dialog (the app is signed and notarized, so there is no "unidentified developer" block): click 打开 | 「第一次打开，系统会问"是从互联网下载的，确定要打开吗"，点"打开"就行。Mac 版已经签名公证，不会被拦。」 |
| B3 | Menu bar icon appears, onboarding window opens | 「右上角菜单栏出现图标，引导页自动弹出。」 |

### B-win. Install on Windows (P1, P3) · about 30 s

| Shot | On screen | Voiceover |
|---|---|---|
| B1 | Run OpenSkydive-Setup.exe (from the browser's download list or the Downloads folder) | 「双击 OpenSkydive-Setup.exe。」 |
| B2 | SmartScreen 「Windows 已保护你的电脑」 (v0.1.5 installer unsigned, 发行者: 发布者未知): click 「更多信息」, then 「仍要运行」. No UAC prompt follows (per-user install). Keep this shot while `windows.signed` is false | 「如果弹出"Windows 已保护你的电脑"，点"更多信息"，再点"仍要运行"。这一步是很多人卡住的地方。不需要管理员密码。」 |
| B2b | Installer: language 「简体中文」 → 确定; 「选择附加任务」: 「登录时启动 OpenSkydive」 is ticked, tick 「创建桌面快捷方式」 too; 下一步 → 安装 (about 15 s) → 「完成 OpenSkydive 安装向导」 with 「打开 OpenSkydive」 ticked → 完成 | 「安装向导一路下一步，建议勾上"创建桌面快捷方式"，以后在桌面就能找到它。」 |
| B3 | The onboarding window opens at once; the tray icon sits in the taskbar overflow (^) | 「装完自动打开引导；托盘图标在右下角的 ^ 里面。」 |

### C. Permissions (P4, P5) · about 40 s (macOS), 10 s (Windows)

| Shot | On screen | Voiceover |
|---|---|---|
| C1 | Onboarding: Welcome page, Next | 「第一次打开会有三步引导。」 |
| C2 | Permissions page: "Grant access" for Accessibility; System Settings opens | 「第一项辅助功能，点"Grant access"，系统设置会自动打开。」 |
| C3 | OpenSkydive not in the list: drag the tile from the helper into the list, switch it on (the "Drop OpenSkydive onto the list above" helper) | 「列表里没有 OpenSkydive 的话，把引导里的图标直接拖进列表，再打开开关。」 |
| C4 | Same for Screen Recording; macOS asks to quit and reopen: accept | 「屏幕录制同样操作；系统要求重开应用时点"退出并重新打开"。」 |
| C5 | All rows 已授权; the shortcuts page shows Control+Space (command bar), Left Control (talk) and Control+Option+Esc (stop). v0.1.8: on the first Accessibility grant a system 录屏 panel may still pop over the pane (#15); dismiss it, Screen Recording follows in C4 | 「两项都变绿就好了。下一页记住快捷键：Control 加空格，呼出指令栏。」 |
| C-win1 | Windows page 1 「琐事交给它」 → 下一步; page 2 「给 OpenSkydive 搭把手」 / 「Windows 运行环境就绪」: 原生助手、交互式桌面会话、标准完整性级别 all 「就绪」 → 继续 | 「Windows 不需要额外授权，第二页三项都显示"就绪"就可以继续。」 |
| C-win2 | Page 3 「随时随地唤起它」: **Ctrl+Alt+Space** opens or closes the command bar; tap **Left Ctrl** to talk (tap again to send, or hold and release); while a task runs, a tap of Left Ctrl stops it and opens the bar listening for a new instruction (holding it corrects the running task by voice; Settings › 快捷键 says 「任务运行中，轻按一下即可停止任务，并打开命令栏重新输入。」, v0.1.6); **Ctrl+Alt+Esc** stops a task → 「开始使用 OpenSkydive」; the command bar opens at the top of the screen. The voice key ignores injected input, so a recorded Left Ctrl tap needs a real key press | 「记住三个键：Ctrl+Alt+空格呼出指令栏；轻点左 Ctrl 说话，任务做到一半想改，再点一下就停下重说；Ctrl+Alt+Esc 直接停止。」 |
| C-win3 | Tray menu (right-click the icon in ^): 「服务：运行中（应用托管）」, 打开命令栏, 停止, 运行环境…, 设置…, 联系支持…, 检查更新…, 退出 | 「托盘菜单里能打开设置、检查更新、联系我们。」 |
| C6 | macOS recovery card: `openskydive://permissions` reopens this page. Windows: tray 「运行环境…」 | 「以后权限出问题，Mac 在浏览器输入 openskydive://permissions，Windows 在托盘点"运行环境"，就能回到这一页。」 |

macOS notes from the v0.1.5 dry run in a clean VM: the first launch fires the system prompts for Input Monitoring
and Screen Recording before onboarding page 2, plus OpenSkydiveNative's prompt to bypass the private window picker;
granting Input Monitoring relaunches the app; page 2 lists Screen Recording, Accessibility and Microphone. v0.1.5
re-prompts after every relaunch and restarts onboarding at page 1 after "Quit & Reopen" (#12): record the Mac take on
v0.1.6 or later and re-check C2 to C5 against it.

### D. Voice model, vision model, first run (P5 to P8, P10) · about 70 s

D1. Voice (P7)

| Shot | On screen | Voiceover |
|---|---|---|
| D1a | Settings (gear on the command bar, or tray 设置…) > 语音 > 「语音模型」 cards with filters 全部/在线/本地/API 密钥/快速/准确/标点. macOS: Apple dictation (built in), Mars Voice, Doubao 2.0, local models. Windows: X-ASR 中英双语 (本地, 134 MB), Windows 语音识别 (Windows 内置, 使用中 by default), Mars 语音 (套餐自带, 登录), 豆包流式语音识别 2.0 (中文首选, 设置), then local SenseVoice Small (中文最准), Whisper, Parakeet, Zipformer. After sign-in Mars Voice is picked automatically | 「设置里的"语音"页可以换语音模型。点一张卡片就切换，显示"使用中"就是当前在用的。登录以后会自动用上 Mars 语音。」 |
| D1b | Scroll to the end: 「词库」 field (comma- or newline-separated, also "heard => meant"); type e.g. `OpenSkydive, 鹈鹕, 剪映` | 「说中文推荐 Mars 语音或豆包；常用的专有名词加进词库，识别会准很多。」 |
| D1c | Windows: if the bar says Windows speech needs 在线语音识别, open Windows 设置 › 隐私和安全性 › 语音 and switch 「在线语音识别」 on, or pick another voice model. The Windows Settings sidebar shows the Microsoft account name and e-mail: blur it | 「Windows 上如果提示语音不可用，到系统设置的"隐私和安全性 > 语音"打开在线语音识别，或者直接换一个语音模型。」 |
| D1d | No microphone: type in the command bar instead | 「没有麦克风也没关系，指令栏直接打字。」 |

D2. Vision model (P6, P8, P10)

| Shot | On screen | Voiceover |
|---|---|---|
| D2a | Settings > 模型 > 「当前提供方」. A fresh install shows `local-qwen4` (`http://127.0.0.1:8130/v1`), a local model that a normal PC does not have. Signed out with no provider, the first task ends with 「还没有可用的模型…」 (code `no_model`) | 「刚装好默认是本地模型，普通电脑上没有。最省事的办法是登录账号。」 |
| D2b | Option 1, the default: sign in (Settings › 账户 › 「前往官网登录」, v0.1.6; it opens the system default browser, which must be the one signed in to the website). The browser opens 「在 <电脑名> 上连接 OpenSkydive?」 → 连接 → 「OpenSkydive 已连接」 → 打开 OpenSkydive. A new account gets a 30-day free trial, and the very next task runs on the hosted default Mars-2.0 Flare (server default since 2026-12-18, Mars_agent 4f73771c5a): no provider, key or Agent-menu pick (docs/account.md, "No model setup"). The command bar's agent capsule shows 「Mars-2.0 Flare」 with the cloud symbol; no model pick is needed or shown | 「最省事：登录账号，新账号送 30 天试用，登录完直接就能用托管模型，不用选模型、不用填任何 key。」 |
| D2c | Option 2: 「添加提供方」 adds `provider-2`; fill 接口地址 (Base URL), 模型名称, 坐标约定, API key; 「保存并重启服务」. v0.1.5 has only 「API Key 环境变量」 (the name of an environment variable, not the key itself); v0.1.6 adds the row 「API Key」 with the placeholder 「粘贴 Key」 (stored in Windows Credential Manager / macOS Keychain, never written to the config file; #11). Show this shot on v0.1.6 or later | 「自己有 API 的话点"添加提供方"，填地址、模型名和 key，点保存并重启服务。模型必须能看图片，纯文本模型用不了。」 |
| D2L1 | Option 3, live video (founder 2026-12-18: the brief's 「视频模型」 is Gemini Live; needs the release after v0.1.9 with 87846ca). 设置 > 模型 > section 「实时视频」 (zh-Hant 「即時影像」, en "Live video"): switch 「实时视频（Gemini Live）」 on, paste a key into 「Gemini API 密钥」 (placeholder 「粘贴 Key」; after saving it reads "Saved in the Keychain · paste to replace", Windows: Credential Manager), 「实时模型」 stays `gemini-3.1-flash-live-preview`, then 「保存并重启服务」. Without a key a red line says 「请粘贴 Gemini API 密钥后再使用实时视频。」. Never show the key itself: paste with the field masked or blur it | 「想让它边看边做，就打开实时视频：在"模型"页打开"实时视频（Gemini Live）"，粘贴你的 Gemini API 密钥，点保存并重启服务。」 |
| D2L2 | The command bar's agent capsule now reads 「智能体 · gemini-3.1-f…-preview · 流式」 with a waveform icon (zh-Hant 串流); hold it 2 s. Linger on the pane footer 「…每秒最多 1 帧。无论是否登录，Google 都按帧向你的密钥计费。」 | 「打开以后指令栏会显示"流式"，它会像看视频一样，实时看着正在操作的窗口。注意，Google 按画面帧向你的密钥计费。」 |
| D2e | 模型 > 智能体 > 「模型速度」 (v0.1.5 shows the raw value `balanced`, #11) | 「嫌慢就把模型速度调快；一个任务只调用一次模型，不是每点一下都烧 token。」 |

D3. First run and recovery (P4, P5)

| Shot | On screen | Voiceover |
|---|---|---|
| D3a | ⌃Space (Windows: Ctrl+Alt+Space; Ctrl+N starts a new task when the bar offers 「继续上一个任务」), type 「打开计算器，算 1024 乘 1024」, Enter. Start with Calculator closed: the run opens it. Windows v0.1.12 with live video on: Calculator opened by itself and showed 1,048,576 with the float 「1024 乘 1024 的结果是 1,048,576。」 about 11 s after Enter (founder 2026-12-18: the voiceover says 1024 × 1024, so the shot must too) | 「按 Control 加空格（Windows 是 Ctrl+Alt+空格），说一句或者打一句，回车。先拿计算器试试：打开计算器，算 1024 乘 1024。」 |
| D3b | macOS menu bar: "Service running"; Windows tray menu 「服务：运行中（应用托管）」; Settings > 服务 | 「菜单栏或托盘里显示"服务运行中"就是正常的。」 |
| D3c | Recovery card: model out of quota or wrong key → Settings > Model, switch provider, "Save and restart service" | 「模型没额度或者 key 填错导致用不了，不用重装，换一个模型、保存并重启服务就恢复了。」 |
| D3d | D3a is shot with live video on (the capsule shows 流式). Before E: 设置 > 模型 > switch 「实时视频（Gemini Live）」 off, 「保存并重启服务」; the capsule returns to the hosted model. Reason (measured 2026-12-18, 4 Mac runs): with Gemini Live as planner the Notes pelican was unreliable (1 crude drawing, 1 empty note reported as done, 1 hang, 1 honest failure), while the hosted model draws it reliably | 「实时视频适合要边看边判断的任务；画画这种精细活，关掉它、用托管模型更稳。」 |

### E. The pelican on a bicycle (P8) · about 40 s

| Shot | On screen | Voiceover |
|---|---|---|
| E1 | macOS: Notes main window visible, pointer on the main display, command bar empty. Notes drawing needs iCloud notes: in a machine without an Apple ID 「添加速绘」 is disabled, Freeform has no pen and Preview's sketch snaps strokes to shapes, so the Mac E chapter is shot on an iCloud-signed Mac (decided 2026-12-18: the MBP, Notes privacy guard on) while A–D come from the clean VM. Windows: nothing open, Paint not running | 「最后来个经典测试。」 |
| E2 | ⌃Space, say or type 「打开备忘录，画一个鹈鹕骑自行车」 (Windows: Ctrl+Alt+Space, Ctrl+N, 「打开画图，画一个鹈鹕骑自行车」); planner Mars-2.0 Flare | 「说：打开备忘录，画一个鹈鹕骑自行车。」（Windows：「打开画图，画一个鹈鹕骑自行车。」） |
| E3 | Real-time footage of the pointer drawing; keep the timer visible. Windows v0.1.5 + Flare: Paint opens about 12 s after Enter, wheels, frame, then the pelican; done about 60 s after Enter with 「已在画图（Paint）中画好了鹈鹕骑自行车的简笔画。」 | 「它自己打开画图、拿起画笔开始画。」 |
| E4 | Finished drawing, hold 2 s; end card: openskydive.bot, GitHub, feedback inside the app | 「画完了。下载地址 openskydive.bot，遇到问题在应用里直接反馈，我们会马上修。」 |

## 4. Checks before recording

1. The download button on openskydive.bot serves the newest release for both systems.
2. Windows installer signing state (`node bin/release.js status`): keep or cut shot B-win B2 accordingly.
3. The voice model cards and the Model page match the shipped build (labels above are from `app/Sources`).
4. Pelican take traps on macOS: Notes main window visible (a hidden Notes opens a single-note window), command bar
   cleared of the previous task, pointer on the display that should show the bar, screen unlocked.
5. Windows clean state on a shared PC: no second user session can run beside the console user, so uninstall
   OpenSkydive, move `%APPDATA%\OpenSkydive` and `%LOCALAPPDATA%\OpenSkydive` aside, free port 18790 (any other
   OpenSkydive service), delete old `OpenSkydive-Setup*.exe` downloads (a re-run of an allowed file skips SmartScreen),
   and use a fresh browser profile. Restore everything afterwards.
6. Windows privacy: close or end `WWAHost.exe` before a take (a Microsoft-account verify dialog with a personal e-mail
   pops over Paint), and blur the account name in Windows Settings shots.
7. The planner: signed in with no other step, `/health` `decider.provider` reads `openskydive-cloud` (Mars-2.0 Flare).
   No pick is needed since 2026-12-18: the server default is Flare. A machine that stored an earlier pick keeps it, so
   on a reused machine check that the capsule reads 「Mars-2.0 Flare」 before D3 and E.
