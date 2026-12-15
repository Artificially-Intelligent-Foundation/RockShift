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

## Measured (macOS, M5 Ultra, 2026-12-15)

| What | Result |
|---|---|
| Headless Claude, same pixel-only task (4 runs each) | median 3 turns vs 7, $0.17 vs $0.43, 19.6 s vs 22.9 s against step-by-step computer use |
| Local grounding (Qwen4-35B-A3B on oMLX, 20 buttons) | 20/20 hits; streaming median 557 ms, non-streaming 692 ms |
| AX plan (key + type + wait) through the app service | about 1 s |

## Architecture

```
agents (Claude Code, Codex, Grok, Antigravity, any MCP client)
   │  MCP over HTTP: http://127.0.0.1:18790/mcp   (or stdio: openskydive mcp)
   ▼
OpenSkydive app service ── request queue (one UI at a time) ── js_reset after every request
   ├─ Engine: plans, local waits (ax_contains / ax_absent / screen_changed / vision)
   ├─ Executor: background capture and input (LCU backend today)
   └─ Vision: any OpenAI-compatible model; streaming with early stop
```

- **Executor.** The first backend is [LCU](https://github.com/amontlabs/lcu). It drives the
  computer-use runtime shipped with the ChatGPT desktop app, captures single windows, and clicks or
  types without moving the pointer or the front app. It needs the ChatGPT app and per-app approval
  (`lcu apps allow <App>`). More backends (native macOS, Linux) are planned behind the same interface
  (`src/executor/`).
- **Vision.** Any endpoint that speaks Chat Completions with image input works. With
  `stream: true`, a grounding answer is used as soon as its coordinate pair closes, and generation
  stops there.

## Quick start

```sh
git clone <this repo> && cd OpenSkydive && npm install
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
  `{locate_click: description}` or `{wait: condition}`. A condition is `{ax_contains}`, `{ax_absent}`,
  `{screen_changed: true}` or `{vision: question}`. Always follow a `locate_click` with a wait: vision
  answers are leads, not proof.

## Roadmap

- [ ] macOS app: menu bar, permission onboarding, settings, the service under the app's own signature
- [ ] Control HUD: hotkey-summoned "talk or type" bar, listening state, stop, interrupt and steer, cursor companion
- [ ] Built-in agent loop for the HUD on configurable local, open or streaming models
- [ ] Multi-target grounding in one request; native executors without the ChatGPT app

## License

MIT. See [LICENSE](LICENSE).
