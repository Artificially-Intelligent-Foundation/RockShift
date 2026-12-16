# Account, plans and cloud features

Signing in is optional. Every local feature (the executor, local models, MCP) works without an account.
An account adds three things: hosted model tokens from a paid plan, log upload for remote troubleshooting,
and long-term memory kept across machines and reinstalls.

Accounts are MarsDataAI accounts: the same sign-in (email code, phone, Google, Apple, WeChat) as
<https://marsdata.ai>. The app never sees a password and never holds a MarsDataAI session. It holds only an
OpenSkydive device token that can do the calls below and nothing else, and that the user can revoke.

## Sign-in

1. The app asks the local service for a sign-in URL (`POST /account/login`).
2. The service makes a random `state` and a PKCE verifier, keeps both in memory for 10 minutes, and answers
   `https://marsdata.ai/openskydive/connect?state=<state>&code_challenge=<S256>&redirect_uri=http://127.0.0.1:<port>/account/callback&device=<host name>`.
3. The app opens that URL in the default browser. The page signs the user in with the website's normal
   sign-in if needed, shows "Connect OpenSkydive on <device>?" and, on approval, redirects the browser to
   `redirect_uri?code=<one-time code>&state=<state>`. The code lives 5 minutes and works once. Cancel sends
   `redirect_uri?error=access_denied&state=<state>`, which the callback page reports.
4. The service checks `state`, then exchanges the code (below) and stores the device token in
   `<state dir>/account.json`, mode 0600. The browser tab shows "You can close this tab".

`redirect_uri` must be `http://127.0.0.1:<port>/account/callback` (loopback only, any port).

## Server API

Base URL `https://marsdata.ai` (override with `OPENSKYDIVE_ACCOUNT_API` or the config's `account.api`).
Every call after the exchange sends `Authorization: Bearer <device token>`. Errors are
`{ "error": "<code>", "message": "<text>" }` with a 4xx or 5xx status. Codes: `invalid_grant` (a bad, expired or
used code, or a PKCE mismatch), `invalid_redirect_uri`, `unauthorized` (missing or revoked token), `invalid_body`,
`payload_too_large`, `unknown_plan`, `not_found`; the model proxy answers 402 `plan_required` or `credits_exhausted`.

| Call | Body | Answer |
|---|---|---|
| `POST /api/openskydive/device/token` | `{code, code_verifier, redirect_uri}` | `{token, account}` |
| `DELETE /api/openskydive/device/token` | none | `{ok: true}`; revokes this device token |
| `GET /api/openskydive/me` | none | `{account}` |
| `GET /api/openskydive/plans` | none (no token needed) | `{plans: [plan]}` |
| `POST /api/openskydive/checkout` | `{plan, currency}` (`usd` or `cny`, either case) | `{url}`; Stripe Checkout, with Alipay for `cny` |
| `POST /api/openskydive/logs` | `{reason, client, files: [{name, text}]}` (at most 4 MB) | `{id}`; a ticket support can read |
| `GET /api/openskydive/memory` | none | `{notes: [{id, text, created_at}]}` |
| `POST /api/openskydive/memory` | `{notes: [{text}]}` (at most 50 per call) | `{ids}` |
| `DELETE /api/openskydive/memory/:id` | none | `{ok: true}` |
| `GET /api/openskydive/support/identity` | none | `{app_id, user_id, token}`; signed Intercom identity |
| `POST /api/openskydive/v1/chat/completions` | OpenAI Chat Completions, streaming | OpenAI-compatible; metered against the plan |

`account` is `{user_id, email, plan, plan_ends_at, credits: {used, limit}, gateway}`. `plan` is `null`
without a paid plan. `gateway` is `null` until a plan is active, then
`{base_url, model, convention, context_tokens}`: the service adds it as the provider `openskydive-cloud`
with the device token as its API key. `convention` is how the model writes coordinates
([models.md](models.md)).

A plan is `{id, name, usd, cny, period, credits, features: [text]}`.

The website needs two more things from the server: `GET <base>/openskydive/checkout?plan=<id>&currency=usd|cny`, a page
that signs the buyer in and redirects to Stripe Checkout (the pricing page links there), and CORS on
`GET /api/openskydive/plans` for `https://openskydive.bot`.

## Plans

A plan lasts 30 days; buying again extends it and carries unspent credits over. Payment activates the plan
through the Stripe webhook, so the app polls `GET /api/openskydive/me` (Refresh). `credits` count billed
hosted-model usage, 1 credit = US$0.01: Starter 190, Pro 2,690, Max 10,000. The hosted model is
`gemini-3.5-flash-lite` with convention `norm1000yx`.

Prices are monthly. The server's `GET /api/openskydive/plans` is the source of truth; the website and the
app read it and show these values only while it cannot be reached.

| Plan | USD | CNY | For |
|---|---|---|---|
| `starter` | 1.9 | 12.9 | Trying hosted models on light daily tasks |
| `pro` | 26.9 | 179 | Everyday use across apps |
| `max` | 100 | 669 | Heavy, all-day automation |

## Log upload

Off until the user sends logs. Each upload is one action the user starts in Settings > Account, after a
sheet that lists what goes out: the service log (`openskydive.log`, last 2 MB), the MCP call log, the
`doctor` report, the app and macOS versions, and an optional note. Screenshots and accessibility trees are
never sent. The answer's `id` is what the user quotes to support.

## Long-term memory

Off until the user turns it on. When on, the agent's 🔴 (user requests and preferences) and ✅ (finished
tasks) observations ([built-in-agent.md](built-in-agent.md)) are added to the account's memory, and the
newest notes are given to the planner at the start of each run. Settings > Account lists the notes and
deletes any of them.
