# Grok Bot over MCP

Status: verified end to end on 2026-12-15, through local command execution. The native connector route is not
possible without a public URL; see Known limits.

| Item | Value |
|---|---|
| Client | Grok Bot for macOS 1.11.3 (`com.anysphere.sand`), updated from 1.2.0 through its own "Restart to Update" |
| Agent location | Grok Bot's cloud computer; connectors are called from Grok's servers |
| Route used | Grok Bot's "Execution on this computer" runs `curl` on the Mac against `http://127.0.0.1:18790/mcp` |
| Tools seen | 2 (`observe`, `act`) |

Grok Bot is a desktop app. It is not the Grok CLI, whose rollout is gated separately (see `AGENTS.md`).

## Why there is no connector entry

Grok Bot adds MCP servers by chat ("Add a custom MCP server called … at …") or in Connect apps → Add a
custom connector. The server is then called from Grok's servers (URL type) or started on the Bot's cloud
computer (command type), never on your Mac. Asked to add `http://127.0.0.1:18790/mcp`, the bot declined:
"a URL connector runs on Grok's servers, so 127.0.0.1 would point at those servers, not your Mac."
Nothing is written to `~/.grokbot/settings.json` (`mcpBoxServers` stays `[]`).

## Use it (verified route)

1. Settings → Computer → Execution on this computer stays at "Ask every time" (the default). Each command
   then shows an approval card with the full command; choose "Allow once" after reading it.
2. Ask in a Grok Bot chat:

   ```text
   Use the OpenSkydive MCP server on my Mac through commands on this local computer (curl to
   http://127.0.0.1:18790/mcp, JSON-RPC over Streamable HTTP, stateless, send Accept: application/json,
   text/event-stream). Use only curl, no python. First call tools/list, then use its tools: …
   ```

3. The bot sends one `curl` per JSON-RPC call, for example:

   ```sh
   curl -s -X POST http://127.0.0.1:18790/mcp -H 'Content-Type: application/json' \
     -H 'Accept: application/json, text/event-stream' --max-time 60 \
     -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"act","arguments":{"app":"com.apple.calculator","steps":[{"key":"Escape"},{"type":"7*8="}],"until":{"ax_contains":"56"},"timeout_ms":8000}}}'
   ```

## Verify

Task "in Calculator compute 7 × 8 and report the display": the bot called `tools/list`, `act` and `observe`
and answered "The display shows 56, with 7 × 8 on the line above it". The service log
(`~/.local/state/openskydive/openskydive.log`) logs each MCP request with its peer and user agent:

```text
2026-12-15T13:10:01.905Z 91463 mcp tools/list from 127.0.0.1 ua=curl/8.7.1
2026-12-15T13:10:35.193Z 91463 mcp tools/call:act from 127.0.0.1 ua=curl/8.7.1
2026-12-15T13:10:36.521Z 91463 unknown act com.apple.calculator ok=true 1327ms
2026-12-15T13:11:14.635Z 91463 mcp tools/call:observe from 127.0.0.1 ua=curl/8.7.1
```

A separate `observe` read Calculator's edit field as `56` and its last expression as `7 × 8`.

## Known limits

- No native connector: Grok Bot's MCP tools only reach servers on the public internet (or a tailnet host,
  Enterprise only). Using OpenSkydive as a real connector would need a public HTTPS URL in front of
  `127.0.0.1:18790` with `OPENSKYDIVE_TOKEN` set and sent as `Authorization: Bearer …` in the connector's
  HTTP headers. That exposes computer control to the internet and needs the founder's approval; it is not
  set up.
- Every command needs an approval click while the policy is "Ask every time". "Always allow" removes the
  clicks but lets every Bot run any command on the Mac.
- The model writes the JSON-RPC by hand, so it may reach for other tools (it tried `python3 -c` once);
  ask for curl only.
- The service is stateless, so a `tools/call` carries no client name: the tool line logs `unknown`, and
  the `mcp … ua=` line is what identifies the caller.
