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
| A1 | Browser, type `openskydive.bot`, home page loads | 「OpenSkydive 只有一个官网：openskydive.bot。」 |
| A2 | Download button; the site picks the build for the visitor's system | 「点下载，网站会自动给你对应系统的安装包：Mac 是 OpenSkydive.dmg，Windows 是 OpenSkydive-Setup.exe。」 |
| A3 | Overlay card: macOS 14+, Apple silicon or Intel; Windows 10 19041+ / 11; Linux planned | 「Mac 需要 macOS 14 以上；Windows 10、11 都行，不用换系统，原来的软件都不受影响。Linux 还在做。」 |
| A4 | GitHub repo `Mars-CRM-Agent/OpenSkydive`, Releases page | 「源码在 GitHub 的 Mars-CRM-Agent/OpenSkydive，安装包也可以在 Releases 里下。」 |

### B-mac. Install on macOS (P4) · about 20 s

| Shot | On screen | Voiceover |
|---|---|---|
| B1 | Open the DMG, drag OpenSkydive into Applications | 「打开 dmg，把 OpenSkydive 拖进"应用程序"。」 |
| B2 | Open it from Applications; no Gatekeeper warning (signed and notarized) | 「Mac 版已经签名公证，双击直接打开。」 |
| B3 | Menu bar icon appears, onboarding window opens | 「右上角菜单栏出现图标，引导页自动弹出。」 |

### B-win. Install on Windows (P1, P3) · about 30 s

| Shot | On screen | Voiceover |
|---|---|---|
| B1 | Run OpenSkydive-Setup.exe | 「双击 OpenSkydive-Setup.exe。」 |
| B2 | If SmartScreen shows "Windows protected your PC": click "More info", then "Run anyway" (show only if the shipped installer is unsigned; check `windows.signed` before recording) | 「如果弹出"Windows 已保护你的电脑"，点"更多信息"，再点"仍要运行"。这一步是很多人卡住的地方。」 |
| B3 | Installer finishes, app starts, tray icon | 「装完自动启动，右下角托盘出现图标。」 |

### C. Permissions (P4, P5) · about 40 s (macOS), 10 s (Windows)

| Shot | On screen | Voiceover |
|---|---|---|
| C1 | Onboarding: Welcome page, Next | 「第一次打开会有三步引导。」 |
| C2 | Permissions page: "Grant access" for Accessibility; System Settings opens | 「第一项辅助功能，点"Grant access"，系统设置会自动打开。」 |
| C3 | OpenSkydive not in the list: drag the tile from the helper into the list, switch it on (the "Drop OpenSkydive onto the list above" helper) | 「列表里没有 OpenSkydive 的话，把引导里的图标直接拖进列表，再打开开关。」 |
| C4 | Same for Screen Recording; macOS asks to quit and reopen: accept | 「屏幕录制同样操作；系统要求重开应用时点"退出并重新打开"。」 |
| C5 | Both rows green; Shortcuts page shows ⌃Space for the command bar | 「两项都变绿就好了。下一页记住快捷键：Control 加空格，呼出指令栏。」 |
| C-win | Windows: no permission prompts; show the tray menu and the command bar shortcut | 「Windows 不需要额外授权，记住呼出指令栏的快捷键就行。」 |
| C6 | Recovery card: `openskydive://permissions` reopens this page | 「以后权限出问题，在浏览器输入 openskydive://permissions 就能回到这一页。」 |

### D. Voice model, vision model, first run (P5 to P8, P10) · about 70 s

D1. Voice (P7)

| Shot | On screen | Voiceover |
|---|---|---|
| D1a | Settings > Voice > "Voice models" cards: Apple dictation (built in), Mars Voice (included with a plan), Doubao streaming ASR 2.0 (best for Chinese), Local | 「设置里的"语音"页可以换语音模型。点一张卡片就切换，显示"In use"就是当前在用的。」 |
| D1b | Pick the one for Chinese, add a few words to "Speech recognition vocabulary" | 「说中文推荐豆包流式识别；常用的专有名词加进词表，识别会准很多。」 |
| D1c | Windows: if the bar says "Windows speech unavailable", open Windows Settings > Privacy & security > Speech, switch on online speech recognition, or pick another voice model | 「Windows 上如果提示语音不可用，到系统设置的"隐私和安全性 > 语音"打开联机语音识别，或者直接换一个语音模型。」 |
| D1d | No microphone: type in the command bar instead | 「没有麦克风也没关系，指令栏直接打字。」 |

D2. Vision model (P6, P8, P10)

| Shot | On screen | Voiceover |
|---|---|---|
| D2a | Settings > Model, "Active provider" list | 「"模型"页决定它用哪个视觉模型看屏幕。」 |
| D2b | Option 1: sign in (Settings > Account), hosted Mars-2.0 Flare / Blaze, nothing else to fill | 「最省事：登录账号，直接用托管的 Mars-2.0，不用填任何 key。」 |
| D2c | Option 2: "Add provider", fill Base URL, Model, API key; Coordinates per model; "Save and restart service" | 「自己有 API 的话点"Add provider"，填地址、模型名和 key，点保存并重启服务。模型必须能看图片，纯文本模型用不了。」 |
| D2d | Option 3: a Gemini Live model as planner for live video | 「想让它边看边做，选 Gemini Live，它会实时看你的窗口画面。」 |
| D2e | Model speed: Fast / Balanced / Thorough | 「嫌慢就把速度调到"Fast"；一个任务只调用一次模型，不是每点一下都烧 token。」 |

D3. First run and recovery (P4, P5)

| Shot | On screen | Voiceover |
|---|---|---|
| D3a | ⌃Space, command bar, type 「打开计算器，算 12 乘 34」, result 408 | 「按 Control 加空格，说一句或者打一句，回车。先拿计算器试一下。」 |
| D3b | Menu bar: "Service running"; Settings > Service | 「菜单栏显示"Service running"就是正常的。」 |
| D3c | Recovery card: model out of quota or wrong key → Settings > Model, switch provider, "Save and restart service" | 「模型没额度或者 key 填错导致用不了，不用重装，换一个模型、保存并重启服务就恢复了。」 |

### E. The pelican on a bicycle (P8) · about 40 s

| Shot | On screen | Voiceover |
|---|---|---|
| E1 | macOS: Notes main window visible, pointer on the main display, command bar empty | 「最后来个经典测试。」 |
| E2 | ⌃Space, say or type 「打开备忘录，画一个鹈鹕骑自行车」 (Windows: 「打开画图，画一个鹈鹕骑自行车」) | 「说：打开备忘录，画一个鹈鹕骑自行车。」 |
| E3 | Real-time footage of the pointer drawing; keep the timer visible | 「它在后台自己找到画笔开始画，你可以继续干别的。」 |
| E4 | Finished drawing, hold 2 s; end card: openskydive.bot, GitHub, feedback inside the app | 「画完了。下载地址 openskydive.bot，遇到问题在应用里直接反馈，我们会马上修。」 |

## 4. Checks before recording

1. The download button on openskydive.bot serves the newest release for both systems.
2. Windows installer signing state (`node bin/release.js status`): keep or cut shot B-win B2 accordingly.
3. The voice model cards and the Model page match the shipped build (labels above are from `app/Sources`).
4. Pelican take traps on macOS: Notes main window visible (a hidden Notes opens a single-note window), command bar
   cleared of the previous task, pointer on the display that should show the bar, screen unlocked.
