# Built-in agent: HTTP API and settings

Reference for the command bar's built-in agent ([README](../README.md#built-in-agent)).

## HTTP API (same port as `/mcp`)

| Request | Body | Reply |
|---|---|---|
| `POST /agent` | `{instruction, provider?, max_turns?}` | `{run_id}`. A run in progress is stopped first. |
| `POST /agent/steer` | `{run_id?, text}` | `{run_id}`. A finished run starts a new one. |
| `POST /agent/stop` | `{run_id?}` | `{run_id, stopped}` |
| `POST /agent/memory/reset` | `{}` | `{reset: true}` |
| `GET /agent/decider` | — | `{decider, provider, claude_model, delegating, bridges, providers}` |
| `POST /agent/decider` | `{decider?, provider?, bridge_id?, claude_model?}` | Updates the decider live (persisted to `config.json`) and returns the new state |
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

## Agent settings (`config.json`, re-read at the start of every run)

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

## Multi-target grounding

With `static_layout`, consecutive `locate_click` steps are grounded on one frame. By default this is
one model call that returns every `point_2d` (`multiTarget: "batch"`). It falls back to one call per
target when the answer is short. The other modes are `"parallel"` and `"sequential"`.
`node bench/grounding-multi.js` compares the three modes.

