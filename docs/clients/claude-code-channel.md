# Claude Code as the command bar's decider

The command bar (HUD) sends what the user says or types to `POST /agent`. By default the service hands
it to an attached MCP agent, so that agent's big model makes every decision. The service only
executes the agent's tool calls: locate_click, waits, typing and the other plan steps run locally on
the fast vision model. The built-in planner (`src/agent/loop.js`) is the fallback when no agent is
attached.

## Start the deciding session

```sh
openskydive claude            # extra claude flags after --, e.g. openskydive claude -- --model opus
```

This starts an interactive Claude Code session in `~/.local/state/openskydive/claude`. The session
loads only the OpenSkydive channel bridge (`openskydive channel`, a stdio MCP server) and
pre-allows its tools: `observe`, `act`, `open_app` and `reply`. Claude Code asks you once per start
to confirm the development channel (`--dangerously-load-development-channels server:openskydive`):
choose "I am using this for local development". Keep the session open; the bridge attaches to
`GET /channel/attach` and `/health` then reports `models.agent.kind: "mcp"`.

On this host, an agent starts the session through `limit-resume`, which picks the Claude account
with quota left; `script-guard` refuses a Claude tab on a hand-picked account. Answer the
development-channel prompt in that tab:

```sh
limit-resume launch --cwd /Volumes/MarsWork/Workspaces/OpenSkydive --title "OSD·决策" --no-advisor \
  --claude-args "$(openskydive claude --args)" --prompt "You are the OpenSkydive command-bar decider. ..."
```

`openskydive claude --args` writes the bridge config and prints the flags only. Orca opens tabs only
in a workspace it manages, so `--cwd` is the repository.

Requirements: Claude Code with channels (checked on 2.1.347), signed in with claude.ai or a Console
API key. On Team and Enterprise plans an admin may have to enable channels. Channels do not work
with `claude -p`.

## What happens to a task

1. The service pushes the user's words, with the `[Pointer: ...]` context line, as a
   `notifications/claude/channel` message with a `run_id` attribute.
2. Claude calls `observe`, `act` and `open_app`. The HUD gets the same `status`, `tool` and
   `step` events as with the built-in planner, so the cursor companion follows each step.
3. Claude ends the task with `reply(run_id, text)`. The service emits that text as the run's `final`
   event.

Steer and stop are handled in the service, because a channel message reaches a busy session only
on its next turn:

- Steer aborts the `act` in flight (within about 200 ms) and returns the user's words as that
  call's result. A call that starts while words are unread is not run. Words that no call picked up
  within 4 s are pushed over the channel.
- Stop aborts the `act` in flight, ends the run, and refuses that run's later calls.

## Drawing

For "画一个鹈鹕骑自行车" the bridge's instructions tell Claude to open a canvas (in Notes: a new
note, the drawing button, the pen), look at a screenshot of it, design the whole figure as
polylines in that screenshot's pixels and draw it in one `act` with a `{draw: ...}` step. That
step uses the real mouse: Notes comes to the front while it draws, then the pointer and the previous
front app come back. Background drags (`strokes`) do not draw on PencilKit canvases. A delegated
run refuses `draw` when the user's words do not ask for a picture.

## Choosing the decider

`agent.decider` in `config.json` sets who decides:

| Value | Who decides |
|---|---|
| `auto` (default) | The attached agent; with none attached, the built-in planner |
| `mcp` | Always the agent; a task fails with a clear message when none is attached |
| `local` | Always the built-in planner |

A request that names `provider` (for example `node test/e2e-agent.js --provider local-qwen4`) always
uses the built-in planner. Benchmarks of the local planner must pass it.

After a service restart, a bridge that was attached within the last 20 s counts as attached, and the
next task waits up to 5 s for it to reattach. Before this grace, such a task would go to the
built-in planner.

## Verified (2026-12-15, Claude Code 2.1.347, Opus 5.5, Team account)

| Check | Result |
|---|---|
| Calculator "12*34+5" through `POST /agent` | First `act` at 5.1 s, final "413" at 12 s |
| Steer 7 s in ("7*7 instead") | Running `act` aborted in 170 ms, final "49" at 15.8 s |
| Stop while `act` runs | `act` aborted at once; Claude reported that nothing more ran |
| Task sent 0.3 s after a service restart | Waited for the bridge to reattach (0.34 s), then delegated |
