# Usage log

A signed-in device records what OpenSkydive did, so support can find a user's failures by user ID and the team can
see which use keeps people paying. It records **what kind of action ran, on which app, and whether it worked**:
never what the user typed or said, what was on screen, or any file.

Signed out, nothing is recorded or kept. Signed in, the log is on; Settings > Account > "Share usage log" turns it
off (`POST /account/usage-log {enabled}`), and turning it off deletes the records still waiting on this machine.
Settings > Account also shows the account's **User ID** with a copy button: the ID a user quotes to support.

## What a record holds

Records are built from an allowlist of named fields. No free text leaves the machine: not the instruction, not the
model's answer, not an error message, not an accessibility label, window title, file name or path, not a
screenshot. An error is sent only as a code from the list below, worked out on the device.

Every record:

| Field | Value |
|---|---|
| `id` | UUID made on the device; the server ignores a repeat |
| `kind` | `action` (one observe, act or open_app) or `run` (one built-in agent run) |
| `at` | start, ISO-8601 UTC |
| `ms` | duration in milliseconds |
| `source` | who asked: `agent` (the built-in planner), `resident`, `channel` (a run handed to an attached agent), or `mcp:<client>` (an MCP client by its self-reported name) |
| `ok` | boolean |
| `error_code` | null when `ok`, else one code below |

An `action` adds:

| Field | Value |
|---|---|
| `tool` | `observe`, `act` or `open_app` |
| `app` | the target app: its bundle id or process name (`com.apple.calculator`, `excel.exe`); a path is cut to its last part without the extension |
| `steps` | number of steps in the act |
| `primitives` | the kind of each step, in order, at most 50: `click`, `type`, `key`, `scroll`, `drag`, `wait`, `shift`, `fill`, `draw`, `jianying`, `sheet`, `other`. `type` says that text was typed, never the text |
| `failed_step` | index of the step that failed, or null |

A `run` adds:

| Field | Value |
|---|---|
| `outcome` | `done`, `error`, `stopped` (the user stopped it) or `paused` (its turn budget ran out) |
| `turns` | model turns |
| `tool_calls` | tool calls over all turns |
| `apps` | the apps it acted on, in first-use order, at most 20, normalised like `app` |
| `planner` | `hosted:<Mars model name>` (lowercased, spaces as dashes: `hosted:mars-1.8-ember`), `local` (a model on this machine) or `byok` (the user's own API key) |

`source` and `app` keep only `[a-z0-9._:-]` after lowercasing, at most 64 characters; anything else reads `other`.
An MCP action that is one step of a run is still recorded as its own `action`, so a run's actions and the run itself
can both be counted.

### Error codes

| Code | Meaning |
|---|---|
| `not_found` | the element, window or text to act on was not there |
| `permission` | Accessibility or Screen Recording missing, or the app not approved |
| `app_not_running` | the target app was not running or could not be opened |
| `timeout` | a step or wait ran out of time |
| `aborted` | the user stopped it, steered, or the client cancelled |
| `renumbered` | element indices changed under another agent's read |
| `vision` | the vision model could not locate the target |
| `executor` | the executor helper could not be reached or crashed |
| `invalid_args` | the request itself was malformed |
| `model` | the planner's model call failed |
| `quota` | the hosted plan's credits ran out or no plan is active |
| `other` | anything else |

## Device

Each upload carries the device once, not per record: `app_version`, `platform` (`darwin` or `win32`),
`os_version`, `arch`, `executor` (`native` or `chatgpt`) and `locale` (for example `zh-Hans`). The device itself is
the signed-in device token: no hardware ID is made or sent.

## Upload

`POST /api/openskydive/usage` with the device token (`Authorization: Bearer osd_…`; an API key answers 403
`forbidden`), body `{device, records}`: at most 200 records and 256 KB. The answer is `{accepted, duplicates}`.
A record with a bad field is skipped and counted in neither; the rest are kept.

The service queues records in `<state dir>/usage-queue.jsonl` (the newest 5,000 are kept: past 5,500 the oldest are dropped) and sends a
batch every 60 s (`OPENSKYDIVE_USAGE_FLUSH_MS` overrides it, for tests), or sooner once 50 are waiting. Sending never blocks or slows an action. On a network error or a 5xx it
keeps the batch and waits 30 s, doubling to 30 minutes. A 401 clears the queue (the device was signed out), a 404
`not_found` (a server without this call) or any other 4xx drops that batch. Signing out clears the queue.

## Server

`crm.openskydive_activity`, one row per record, with the account's `user_id` and the `device_id` of the token
that sent it, kept 400 days and deleted with the account. Indexes: `(user_id, occurred_at desc)` for support,
`(occurred_at)` for daily analysis. Two views:

- `crm.openskydive_activity_daily`: per user and day: actions, failed actions, runs, the apps used and the most
  frequent error code.
- `crm.openskydive_account_activity`: per user: first and last active day, active days, actions, failure rate,
  runs by `source` and `planner`, current plan and its end, paid orders and credits used (joined from
  `crm.openskydive_subscription`, `crm.openskydive_order` and `crm.openskydive_usage`), so paying and non-paying users can be
  compared on how they use the app.

Support finds a user's recent failures by the User ID (or email) with the database tools of Mars CRM; a log bundle
the user sent (`OSL-…`) belongs to the same `user_id`.
