<p align="center"><img src="design/icon/OpenSkydive-1024.png" width="128" height="128" alt="OpenSkydive icon"></p>

<p align="center"><b>English</b> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a></p>

# OpenSkydive

**Fast computer use for any AI agent.** Agents get one MCP call for each intent, waits run on the
local machine, and every action happens in the background. Vision runs on any model you choose: a
local model, an open-weight model, or a streaming one.

Most computer-use agents spend one model turn per action: screenshot, think, click, screenshot again.
OpenSkydive keeps that loop on your machine. The agent sends a whole plan, such as "click these three
buttons, then wait until the display says 56". OpenSkydive runs the plan and checks each step
locally: it reads accessibility text, compares frame hashes, or asks a small local vision model. It
returns once, with timings and the final state.

> OpenSkydive is an independent open-source project. It is not affiliated with, endorsed by or
> connected to OpenAI. See [NOTICE.md](NOTICE.md).

## Features

- **One call per intent.** Two MCP tools, `observe` and `act`. One `act` call carries a whole plan:
  clicks, keys, typing, scrolling, dragging, drawing and waits.
- **Local waits.** OpenSkydive checks each step on your machine. It reads accessibility text, compares
  frame hashes or asks a small local vision model, with no model round trip per click.
- **Vision on the model you choose.** Any OpenAI-compatible endpoint with image input: local Qwen4,
  Ollama, LM Studio, vLLM, llama.cpp or a hosted gateway. With streaming, a click target is used as
  soon as its coordinates arrive.
- **Its own macOS executor.** It needs only Accessibility and Screen Recording. No ChatGPT or Codex
  app, account or sign-in.
- **A macOS app (preview).** Menu bar and Dock, permission onboarding, settings and a command bar
  (Ctrl+Space by default). Type or speak an instruction, in English or Chinese. Ctrl+Option+Esc stops
  a run.
- **A built-in agent.** The command bar runs its own planner on a local or open model. It streams its
  progress; you can steer it with a new message or stop it at any moment.
- **Safe defaults.** The service listens only on `127.0.0.1`, and its agent endpoints refuse browser
  requests. Browsers, password managers and terminals are never approved for control.
  `OPENSKYDIVE_TOKEN` adds a bearer token.

## Highlights

### Background mode (default)

The agent works in an app behind your windows while you keep typing in yours. OpenSkydive captures
one app window, not your whole screen. It clicks and types through the accessibility tree and posts
pointer events to that app only, so your pointer and your front app never move. Every MCP call
(`observe`, `act`) and every built-in agent run starts in this mode.

### Active mode (foreground, on request)

Ask for an app in front ("bring Calculator to the front", "把计算器切到前台") and the agent brings it
forward, launching it if needed, so you can watch every step. The agent never chooses this on its
own: an unrequested switch is refused and the work stays in the background. A new message replans;
the stop key ends the run. In both modes a cursor companion glides to each step's target with a
caption, while your real pointer stays where it is.

### Multi-agent access

Any MCP client connects over HTTP (`http://127.0.0.1:18790/mcp`) or stdio (`openskydive mcp`).
Nine clients have been connected and checked end to end; see [Supported platforms](#supported-platforms).
Several agents can work at the same time:

- One shared request queue runs one UI action at a time, so agents never fight over a window.
- Each agent gets its own on-screen cursor with its name.
- Settings → Connected agents lists every client with its calls, failures and last call.
- The command bar can hand its decisions to an attached agent, such as a Claude Code session
  ([guide](docs/clients/claude-code-channel.md)). The built-in planner is the fallback.

## Supported platforms

| Operating system | Status |
|---|---|
| macOS | Available: service, MCP endpoint, native executor; menu-bar app and command bar in preview |
| Linux | Planned, behind the same executor interface (`src/executor/`) |

| Agent | Kind | Status |
|---|---|---|
| Claude Code | Terminal agent | Verified 2026-12-15, benchmarked |
| DeepSeek Harness (`dsh`) | Terminal agent | Verified 2026-12-15 |
| WorkBuddy | Desktop app | Verified 2026-12-15 |
| 豆包工作 / Doubao | Desktop app | Verified 2026-12-15 |
| Grok Bot | Desktop app, cloud agent | Verified 2026-12-15 |
| OpenCode | Open-source terminal agent | Verified 2026-12-16 |
| Oh My Pi (`omp`) | Open-source terminal agent | Verified 2026-12-16 |
| OpenClaw | Open-source agent | Verified 2026-12-16 |
| Hermes Agent | Open-source agent | Verified 2026-12-16 |
| Codex CLI, Grok CLI, Antigravity | Terminal agent, agent IDE | Standard MCP config |
| Any other MCP client | HTTP or stdio | Open protocol |

Configuration lines for each client are in [Connect an agent](#connect-an-agent).

## Measured (macOS, M5 Ultra, 2026-12-15)

| What | Result |
|---|---|
| Headless Claude, same pixel-only task (4 runs each) | median 3 turns vs 7, $0.17 vs $0.43, 19.6 s vs 22.9 s against step-by-step computer use |
| Local grounding (Qwen4-35B-A3B on oMLX, 20 buttons) | 20/20 hits; streaming median 557 ms, non-streaming 692 ms |
| AX plan (key + type + wait) through the app service | about 1 s |
| Built-in agent on Calculator through `POST /agent` (10 runs each, display checked independently) | local Qwen4 9/10, median 5.0 s, 4 turns; Gemma 4 26B on Google's gateway 10/10, median 19.9 s; Gemini Live (realtime, optional) 10/10, median 2.9 s, 2 turns; steer and stop pass on all three |
| Multi-target grounding, 6 buttons on one frame | one call 1143 ms, parallel 1302 ms, sequential 2103 ms; 30/30 agreement |

## Architecture

```
agents (Claude Code, Codex, Grok, Antigravity, DeepSeek Harness, any MCP client)
   │  MCP over HTTP: http://127.0.0.1:18790/mcp   (or stdio: openskydive mcp)
   ▼
HUD (macOS app) ── POST /agent, /agent/steer, /agent/stop · GET /events (SSE)
   ▼
OpenSkydive app service ── request queue (one UI at a time) ── js_reset after every request
   ├─ Agent: planner loop on any tool-calling chat model; streams, interrupts, steers
   ├─ Engine: plans, local waits (ax_contains / ax_absent / screen_changed / vision)
   ├─ Executor: background capture and input (macOS today)
   └─ Vision: any OpenAI-compatible model; streaming with early stop
```

- **Executor.** The default macOS executor is OpenSkydive's own helper, `OpenSkydiveNative.app` (inside
  OpenSkydive.app; `native/`): Accessibility tree, single-window ScreenCaptureKit capture, AX actions, keys and
  Unicode text posted to the target app, and background pointer events, without moving the pointer or the
  front app. It needs no ChatGPT or Codex. The optional `chatgpt` backend (`OPENSKYDIVE_EXECUTOR=chatgpt`)
  drives the computer-use runtime shipped with the ChatGPT desktop app instead; it starts that runtime directly from the installed app (signed by OpenAI; `chatgptApp` in the config
  file or `OPENSKYDIVE_CHATGPT_APP` names another copy; see NOTICE.md). Install the ChatGPT desktop app with
  its defaults; no ChatGPT or Codex sign-in, Codex activation or Codex CLI is needed. Each request is one turn that
  ends natively, so no event tap or capture stream outlives it, and text with Chinese or
  other non-keyboard characters is pasted in plain text runs. An app a task names is approved automatically;
  browsers, password managers and terminals never are. `openskydive trust allow|revoke|list` manages
  approvals by hand. More backends (native macOS, Linux) are planned behind the same interface
  (`src/executor/`).
- **Vision.** Any endpoint that speaks Chat Completions with image input works. With
  `stream: true`, a grounding answer is used as soon as its coordinate pair closes, and generation
  stops there.

## Quick start

```sh
git clone <this repo> && cd OpenSkydive && npm install
npm link                                # puts the `openskydive` command on PATH
node bin/openskydive.js doctor          # executor and vision provider reachable?
node bin/openskydive.js serve           # app service on http://127.0.0.1:18790/mcp
node test/e2e-http.js                   # end-to-end check on Calculator (macOS)
```

## Connect an agent

| Agent | Registration |
|---|---|
| Claude Code | `claude mcp add --transport http openskydive http://127.0.0.1:18790/mcp` |
| Codex CLI | `~/.codex/config.toml`: `[mcp_servers.openskydive]` with `url = "http://127.0.0.1:18790/mcp"` |
| Grok CLI | `~/.grok/config.toml`: `[mcp_servers.openskydive]` with `url = "http://127.0.0.1:18790/mcp"` |
| Antigravity | `~/.gemini/config/mcp_config.json`: `"openskydive": {"url": "http://127.0.0.1:18790/mcp"}` |
| DeepSeek Harness (`dsh`) | `~/.dsh/cordis.patch.yml`: insert a `@deepseek-ai/dsh-mcp-client` entry with `transport: streamable-http` and `url: http://127.0.0.1:18790/mcp` ([guide](docs/clients/deepseek-harness.md)) |
| OpenCode | `~/.config/opencode/opencode.json`: `mcp.servers.openskydive` with `"type": "remote"` and `"url": "http://127.0.0.1:18790/mcp"` ([guide](docs/clients/opencode.md)) |
| Oh My Pi (`omp`) | `~/.omp/agent/mcp.json`: `"openskydive": {"type": "http", "url": "http://127.0.0.1:18790/mcp"}` ([guide](docs/clients/oh-my-pi.md)) |
| OpenClaw | `openclaw mcp add openskydive --url http://127.0.0.1:18790/mcp --transport streamable-http` (saves `mcp.servers.openskydive` in `~/.openclaw/openclaw.json`) ([guide](docs/clients/openclaw.md)) |
| Hermes Agent | `~/.hermes/config.yaml`: `mcp_servers.openskydive` with `url: "http://127.0.0.1:18790/mcp"` and header `X-OpenSkydive-Client: hermes-agent` ([guide](docs/clients/hermes-agent.md)) |
| WorkBuddy (desktop) | `~/.workbuddy-ai/mcp.json`: `"openskydive": {"type": "http", "url": "http://127.0.0.1:18790/mcp"}`, then Trust it under Custom connectors ([guide](docs/clients/workbuddy.md)) |
| 豆包工作 / Doubao (desktop) | 插件 · 技能 → 添加 → 新建自定义连接器: HTTP, `http://127.0.0.1:18790/mcp` ([guide](docs/clients/doubao.md)) |
| Grok Bot (desktop) | No local connector (its connectors run on Grok's servers); it calls the endpoint with curl through "Execution on this computer" ([guide](docs/clients/grok-bot.md)) |
| Any stdio-only client | command `node /path/to/OpenSkydive/bin/openskydive.js mcp` |

Set `OPENSKYDIVE_TOKEN` to require `Authorization: Bearer <token>` on the HTTP endpoint.

## Models

Configure providers in `~/.config/openskydive/config.json`, or with `OPENSKYDIVE_BASE_URL`,
`OPENSKYDIVE_MODEL`, `OPENSKYDIVE_CONVENTION`, `OPENSKYDIVE_STREAM` and `OPENSKYDIVE_API_KEY_ENV`:

```json
{
  "provider": "local-qwen4",
  "providers": [
    { "name": "local-qwen4", "baseUrl": "http://127.0.0.1:8130/v1", "model": "qwen4", "convention": "norm1000",
      "stream": true, "extraBody": { "chat_template_kwargs": { "reasoning_effort": "off" } } },
    { "name": "ollama", "baseUrl": "http://127.0.0.1:11434/v1", "model": "qwen2.5vl:7b", "convention": "pixels", "stream": true },
    { "name": "openrouter", "baseUrl": "https://openrouter.ai/api/v1", "model": "qwen/qwen2.5-vl-72b-instruct",
      "apiKeyEnv": "OPENROUTER_API_KEY", "convention": "pixels", "stream": true }
  ]
}
```

`convention` sets how the model writes coordinates: `norm1000` (Qwen native `point_2d`), `norm1`
(fractions) or `pixels`. A wrong convention puts clicks in the wrong place, so benchmark a new model
first. Only `local-qwen4` has been measured; the other entries are untested examples.

## Tools

- `observe {app, screenshot?}`: full accessibility tree, with element indices for `act`.
- `act {app, steps, until?, timeout_ms?, screenshot?, static_layout?}`: steps run in order. Each step is
  `{click: index | [x, y]}`, `{type}`, `{key}`, `{scroll: {target, direction, pages}}`,
  `{drag}`, `{strokes}`, `{draw}`, `{locate_click: description}` or `{wait: condition}`. A condition is `{ax_contains}`, `{ax_absent}`,
  `{screen_changed: true}` or `{vision: question}`. Always follow a `locate_click` with a wait: vision
  answers are leads, not proof.
- Drawing. `{strokes: [[[x, y], ...], ...]}` drags in the background, which PencilKit canvases (Notes
  drawings, Markup, Freeform) take as taps. `{draw: [[[x, y], ...], ...]}` draws the same polylines,
  in window screenshot pixels, with the real mouse: the app comes to the front, each line is posted
  as HID events (`src/executor/pen.js`), then the pointer and the previous front app come back. Use
  it only when the user asks for a picture; a delegated run refuses it otherwise.

## Built-in agent

The HUD sends a plain-language instruction and OpenSkydive carries it out itself (`src/agent/`). A
planner loop runs on any OpenAI-compatible chat model with tool calling: local Qwen4 on oMLX by
default, or Ollama, LM Studio, vLLM, llama.cpp or a hosted open-model gateway.

- **Streaming throughout.** Model text streams to the HUD. Each tool call runs the moment its
  arguments are complete, while the model is still writing the next one.
- **Interrupt and steer.** A new message cancels the running model stream and the running step, then
  the agent replans with it. Stop ends the run within milliseconds.
- **Small tools, strict schemas.** `observe`, `click` (element index, description or pixels),
  `type_text`, `press_key`, `scroll`, `wait_for` and `open_app` each map to one engine plan. The
  arguments are validated before anything runs. Every result lists what changed on screen since the
  model last looked.
- **Front only on request.** `activate_app` brings an app to the front. The model is offered it only
  after the user asks for that in words ("bring Calculator to the front", "把计算器切到前台"); otherwise
  every app stays in the background and an unrequested call is refused.
- **Drawing needs a planner that can design a figure.** Once the user asks for a picture ("画", "draw",
  "sketch"), a hosted planner gets the `draw` tool and a note on how to draw. A local planner does
  not: it answers that drawing needs Claude deciding the command bar (`openskydive claude`) or a
  hosted model. A provider's `canDraw` overrides this.
- **Success comes only from tool results.** A turn without tool calls is the answer. Text the model
  writes is never treated as an action.

### HTTP API (same port as `/mcp`)

| Request | Body | Reply |
|---|---|---|
| `POST /agent` | `{instruction, provider?, max_turns?}` | `{run_id}`. A run in progress is stopped first. |
| `POST /agent/steer` | `{run_id?, text}` | `{run_id}`. A finished run starts a new one. |
| `POST /agent/stop` | `{run_id?}` | `{run_id, stopped}` |
| `POST /agent/memory/reset` | `{}` | `{reset: true}` |
| `GET /events` | `?run_id=`, `Last-Event-ID` | SSE stream, one JSON object per `data:` line |

Events carry `type` and `run_id`:

- `{type: "status", state: "planning" | "acting" | "done" | "stopped" | "error", message?}`
- `{type: "text", delta}`: streamed model text.
- `{type: "step", app, action, label?, point?, x?, y?, window_frame?}`: sent just before each action.
  `point` is in global screen points (top-left origin of the main display). For a pixel or vision
  target, it is converted through the window frame. For an AX element, it is the element's own centre
  when the service may use the Accessibility API (`/health` reports `ax_trusted`).
- `{type: "tool", name, state: "started" | "done" | "failed", ms?, note?}`
- `{type: "turn", n, ms, first_token_ms, tool_calls}`
- `{type: "final", ok, text, turns, tool_calls, ms}`

A subscriber without `Last-Event-ID` first receives the events of the run in progress, so connecting
just after `POST /agent` misses nothing. A ping comment is sent every 15 s. Requests that carry an
`Origin` header, and POSTs that are not `application/json`, are refused, so a web page cannot drive
the desktop. `OPENSKYDIVE_TOKEN` applies here as well.

### Agent settings (`config.json`, re-read at the start of every run)

```json
{
  "agent": { "provider": "local-qwen4", "speed": "fast", "instructions": "Answer in one sentence." }
}
```

- `speed`: `fast` sets reasoning off, `balanced` low, `thorough` high. Reasoning is set only on
  providers whose `extraBody` already carries `chat_template_kwargs.reasoning_effort`.
- Turn budget: a run keeps going while it makes progress, up to 40 (`fast`), 60 (`balanced`) or 100
  (`thorough`) model turns, or `agent.maxTurns`. It pauses early when it stalls: 5 turns in a row whose
  calls all failed, or a loop (the last turns repeat a cycle of up to 12 turns three times, with the
  same calls leaving the app in the same states). Repeating a call that changes the app, such as
  scrolling a long list, counts as progress. A steer starts a fresh budget. A paused run
  asks the model for a short report of what is done and what is left, ends with state `error` and
  message `paused: …`, and continues on the same thread when the user replies "continue".
- `instructions`: appended to the planner's system prompt.
- Memory: the last 8 runs' instructions and answers, in
  `~/.local/state/openskydive/agent-memory.json`, are shown to the planner as context.
- A provider may take its key from `apiKey`, from `apiKeyEnv`, or from `apiKeyCommand` (an argv array,
  for example a Keychain lookup).
- **Realtime brain (optional, off by default).** A provider with `"realtime": "gemini-live"` runs the
  same loop over a Gemini Live session (`src/agent/realtime.js`). It is enabled only with
  `agent.realtime: true`.

### Multi-target grounding

With `static_layout`, consecutive `locate_click` steps are grounded on one frame. By default this is
one model call that returns every `point_2d` (`multiTarget: "batch"`). It falls back to one call per
target when the answer is short. The other modes are `"parallel"` and `"sequential"`.
`node bench/grounding-multi.js` compares the three modes.

## Roadmap

- [ ] macOS app: menu bar, permission onboarding, settings, the service under the app's own signature
- [ ] Control HUD: hotkey-summoned "talk or type" bar, listening state, stop, interrupt and steer, cursor companion
- [x] Built-in agent loop for the HUD on configurable local, open or streaming models
- [x] Multi-target grounding in one request
- [x] Native macOS executor without the ChatGPT app (default; Electron apps still to do)

## License

MIT. See [LICENSE](LICENSE).
