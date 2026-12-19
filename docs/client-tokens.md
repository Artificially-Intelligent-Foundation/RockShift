# Per-Client Tokens and App Grants

OpenSkydive's app approvals (`src/trust.js`, `src/executor/approvals.js`) are host-wide: once an app is approved (or reachable by the native helper), every MCP client on `/mcp` can drive it. This document specifies optional **per-client bearer tokens** that bind an MCP caller to an explicit allowlist of app identifiers and return a stable, machine-readable error when a call targets an ungranted app.

Default behaviour is unchanged: existing local clients connecting without an `Authorization` header keep working as before when `OPENSKYDIVE_TOKEN` is unset.

---

## 1. How callers are identified on `/mcp` today

In `src/http.js`, `resolveHttpClient()` infers a caller label for logs, HUD display, and element-index ownership (`owner`) from:

1. `x-openskydive-client` header or `?client=` query parameter
2. `initialize` JSON-RPC `params.clientInfo.name` (issuing an `mcp-session-id`)
3. `mcp-session-id` header
4. Non-generic `User-Agent` token
5. Fallback to the last seen client name or `"unknown"`

These labels are self-reported and unauthenticated. Separately, `OPENSKYDIVE_TOKEN` (when set) acts as a single shared bearer secret that grants unrestricted access to all HTTP routes and all apps.

---

## 2. Token model

Per-client tokens are stored in the service state directory:

- macOS: `~/.local/state/openskydive/tokens.json`
- Windows: `%LOCALAPPDATA%\OpenSkydive\tokens.json`
- Override: `OPENSKYDIVE_TOKENS_FILE`

File format (`mode 0600`, written atomically via temp file + rename):

```json
{
  "version": 1,
  "tokens": [
    {
      "id": "tok_a1b2c3d4",
      "name": "excel-bot",
      "hash": "<sha256 hex of secret>",
      "prefix": "osd_tok_7f3a",
      "allowedApps": ["com.microsoft.Excel", "com.apple.calculator"],
      "createdAt": "2026-12-19T09:00:00.000Z"
    }
  ]
}
```

Design properties:

- **Hashed at rest:** Only the SHA-256 digest of the bearer secret (`osd_tok_<48 hex>`) is stored; plaintext is printed once at creation. Comparisons use constant-time `timingSafeEqual`.
- **Canonical app IDs:** Every entry in `allowedApps` is normalized through `platform.appId()`:
  - macOS: bundle identifier (e.g. `com.apple.calculator`, `com.microsoft.Excel`; `.app` paths resolve via `Info.plist`).
  - Windows: lower-case image name (`notepad.exe`) or AppUserModelID (`Microsoft.WindowsCalculator_8wekyb3d8bbwe!App`).
- **Fail-closed:** An empty `allowedApps` list permits **no** apps. High-risk apps (`HIGH_RISK` in `src/executor/approvals.js`) cannot be granted.
- **Hot reload:** The service checks the file's `mtimeMs` and `size` before authenticating, so CLI changes (`create`, `grant`, `revoke-app`, `revoke`) take effect immediately without restarting the service.

---

## 3. HTTP authentication and route scoping

Routes `/health` and `GET /account/callback` remain public on loopback. All other HTTP routes and WebSocket upgrades evaluate `Authorization: Bearer <secret>` in this order:

| Case | `Authorization` header | `OPENSKYDIVE_TOKEN` | `/mcp` | Non-`/mcp` routes (`/agent`, `/events`, `/account`, `/channel/*`, `/voice/*`, `/shutdown`, WS) |
|---|---|---|---|---|
| 1. Local default | Absent | Unset | Allowed (unrestricted) | Allowed (unrestricted) |
| 2. Operator required | Absent | Set | `401 unauthorized` | `401 unauthorized` |
| 3. Operator token | Matches `OPENSKYDIVE_TOKEN` | Set | Allowed (unrestricted) | Allowed (unrestricted) |
| 4. Per-client token | Matches active entry in `tokens.json` | Set or unset | Allowed (scoped to `allowedApps`) | `403 token_scope_denied` |
| 5. Invalid / revoked | Present, matches nothing | Set or unset | `401 invalid_token` | `401 invalid_token` |

Case 5 is deliberate: even when `OPENSKYDIVE_TOKEN` is unset, a revoked or misspelled bearer token is rejected with `401 invalid_token` instead of falling back to unrestricted local access.

---

## 4. Enforcement before execution

When an MCP request authenticated with a per-client token invokes `observe` or `act`:

1. **Before** acquiring a lane, taking the host desk lock, updating `keepWidth`, or invoking the executor/helper, `Runtime.call()` resolves `args.app` to a canonical app ID without launching the app:
   - macOS: bundle IDs pass through directly; `.app` paths and display names resolve via `resolveBundleId()` (`src/executor/app-id.js`).
   - Windows: normalized synchronously via `platform.appId()`.
2. If `args.app` is missing, cannot be resolved to a canonical ID, or its lowercased ID is not in the token's `allowedApps`, the call is denied immediately.
3. No app is launched or focused, no window/AX probe runs, and the response does not enumerate the token's allowed apps.
4. `initialize` and `tools/list` still succeed for valid per-client tokens.
5. Element-index ownership (`owner`) falls back to `token:<id>:<client>` when no `mcp-session-id` is present, isolating sessions across tokens.

---

## 5. Stable machine-readable error codes

### HTTP transport errors (`401` / `403`)

Returned with `Content-Type: application/json`:

```json
{
  "ok": false,
  "error": {
    "code": "invalid_token",
    "message": "Invalid or revoked bearer token"
  }
}
```

Codes:

- `unauthorized` (HTTP `401`): `OPENSKYDIVE_TOKEN` is configured and no bearer token was supplied.
- `invalid_token` (HTTP `401`): a bearer token was supplied that does not match `OPENSKYDIVE_TOKEN` or any active client token.
- `token_scope_denied` (HTTP `403`): a per-client token was used on a non-`/mcp` route or WebSocket upgrade.

### MCP tool denial (`observe` / `act`)

Returned as an MCP `CallToolResult` with `isError: true`, carrying the same JSON payload in both `content[0].text` (for text-only clients) and `structuredContent` (for structured clients):

```json
{
  "ok": false,
  "error": "App \"com.apple.Notes\" is not allowed for this token",
  "error_code": "app_not_allowed",
  "app": "com.apple.Notes",
  "resolved_app": "com.apple.Notes",
  "token_id": "tok_a1b2c3d4"
}
```

When `args.app` cannot be resolved to a canonical app ID, `resolved_app` is `null`. Telemetry (`src/telemetry/record.js`) maps the refusal to `error_code: "permission"` without recording secrets.

---

## 6. CLI management

```bash
# Create a token allowed to drive Calculator and Excel (prints secret once)
openskydive token create excel-bot --app com.apple.calculator --app com.microsoft.Excel

# Machine-readable output for scripts
openskydive token create excel-bot --app com.apple.calculator --json

# List tokens (never prints secrets or hashes)
openskydive token list

# Add or remove app grants on an existing token (by id or unique name)
openskydive token grant tok_a1b2c3d4 --app com.apple.Notes
openskydive token revoke-app tok_a1b2c3d4 --app com.apple.Notes

# Revoke a token immediately
openskydive token revoke tok_a1b2c3d4
```

Clients connect to `/mcp` with the standard `Authorization` header:

```json
{
  "mcpServers": {
    "openskydive": {
      "url": "http://127.0.0.1:18790/mcp",
      "headers": {
        "Authorization": "Bearer osd_tok_..."
      }
    }
  }
}
```

Stdio clients (`openskydive mcp`) can pass the same token via `OPENSKYDIVE_TOKEN=osd_tok_...`.

---

## 7. Platform parity (`app/` and `app-win/`)

At the service layer, `tokensPath()` and `appId()` are implemented on both `src/platform/darwin.js` and `src/platform/win32.js`, so macOS and Windows share the same store format, HTTP status codes, MCP error contract, and CLI commands.

Neither the macOS app (`app/`) nor the Windows app (`app-win/`) currently exposes a UI for service tokens or app approvals. If a future Settings pane adds client-token management, both apps must implement the same list/create/grant/revoke flows against `tokens.json` (or local service endpoints) with matching `en`, `zh-Hans`, and `zh-Hant` localization keys.
