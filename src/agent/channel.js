// The channel hub: MCP agents that take the command bar's words (src/channel/bridge.js, one per
// Claude Code session started with `openskydive claude`) attach here, and the newest one decides.
//   GET  /channel/attach?client=<name/version>  SSE; each `data:` line is {type: task|steer,
//        run_id, text} for the agent. The newest attached bridge receives; others stay idle.
//   GET  /channel/tools   the tools the bridge offers its agent (observe, act, open_app, reply)
//   POST /channel/call    {name, arguments} -> MCP CallToolResult. Calls are attributed to the
//        delegated run in progress (reply names its run_id); with none they run as plain MCP calls.
// Like /agent, these drive the desktop: requests with an Origin header are refused.
// <logDir>/channel-alive is touched while a bridge is attached, so a restarted service knows one was
// live a moment ago and waits for it to reattach instead of handing the next task to its own planner.
import { statSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { TOOLS } from "../tools.js";
import { DelegateRun, CLIENT } from "./delegate.js";

export const CHANNEL_TOOLS = [
  ...TOOLS,
  {
    name: "open_app",
    description: "Launch an app in the background (it is not brought to the front unless front: true, which only the user may ask for).",
    inputSchema: { type: "object", required: ["app"], properties: { app: { type: "string", description: "Bundle id, app name or .app path" }, front: { type: "boolean" } } },
  },
  {
    name: "reply",
    description: "Answer the command bar user for the task run_id: one or two short sentences in the user's language. Call it once, when the task is done or cannot be done.",
    inputSchema: { type: "object", required: ["run_id", "text"], properties: { run_id: { type: "string" }, text: { type: "string" } } },
  },
];

const REATTACH_MS = 15000; // a bridge that just dropped (service or session restart) counts as attached
const BEAT_MS = 15000;
const WAIT_MS = 5000; // how long a delegated run waits for it to come back

const json = (res, code, v) => { res.writeHead(code, { "content-type": "application/json" }); res.end(JSON.stringify(v)); };

export class Channel {
  constructor(rt, runs) {
    this.rt = rt;
    this.runs = runs; // RunManager: delegated runs live in runs.runs like built-in ones
    this.bridges = []; // newest last: {id, client, write}
    this.ids = 0;
    this.waiters = new Set();
    this.alive = rt.cfg?.logDir ? join(rt.cfg.logDir, "channel-alive") : null;
    let touched = 0;
    try { touched = this.alive ? statSync(this.alive).mtimeMs : 0; } catch { /* never attached */ }
    this.lastDetach = Date.now() - touched < BEAT_MS + 5000 ? Date.now() : 0;
  }

  touch() { try { if (this.alive) writeFileSync(this.alive, new Date().toISOString()); } catch { /* best effort */ } }

  attached() { return this.bridges.at(-1) ?? null; }

  // Resolves with the attached bridge, or null after ms.
  waitAttach(ms = WAIT_MS) {
    if (this.attached()) return Promise.resolve(this.attached());
    return new Promise((ok) => {
      const done = (b) => { clearTimeout(t); this.waiters.delete(done); ok(b); };
      const t = setTimeout(() => done(null), ms);
      t.unref?.();
      this.waiters.add(done);
    });
  }

  // The last bridge dropped: a delegated run in progress fails unless one reattaches within WAIT_MS
  // (a dropped stream comes back in about 0.5 s; a closed session never does).
  async orphaned() {
    const run = this.runs.active;
    if (!(run instanceof DelegateRun) || run.result) return;
    if (!(await this.waitAttach())) run.finish(false, "The MCP agent disconnected before finishing the task.", "error");
  }

  label() { return this.attached()?.client ?? "MCP agent"; }

  send(msg) {
    const b = this.attached();
    if (!b) return false;
    b.write(msg);
    this.rt.log?.(`channel -> ${b.client} ${msg.type} ${msg.run_id}`);
    return true;
  }

  // agent.decider: "auto" (default) delegates when an agent is attached, "mcp" always, "local" never.
  // An explicit provider in the request picks the built-in planner.
  delegates(settings, provider) {
    const d = settings.decider ?? "auto";
    if (provider || d === "local") return false;
    if (d === "mcp") return true;
    return !!this.attached() || Date.now() - this.lastDetach < REATTACH_MS;
  }

  run(opts) { return new DelegateRun({ ...opts, hub: this, rt: this.rt }); }

  async route(req, res, url) {
    if (req.headers.origin) return json(res, 403, { error: "browser requests are not accepted" });
    if (req.method === "GET" && url.pathname === "/channel/attach") return this.attach(req, res, url);
    if (req.method === "GET" && url.pathname === "/channel/tools") return json(res, 200, { tools: CHANNEL_TOOLS });
    if (req.method === "POST" && url.pathname === "/channel/call") {
      if (!/^application\/json\b/i.test(req.headers["content-type"] ?? "")) return json(res, 415, { error: "content-type must be application/json" });
      const chunks = [];
      for await (const c of req) chunks.push(c);
      let body;
      try { body = JSON.parse(Buffer.concat(chunks).toString("utf8") || "{}"); } catch { return json(res, 400, { error: "body is not JSON" }); }
      return json(res, 200, await this.call(String(body.name ?? ""), body.arguments ?? {}));
    }
    return json(res, 404, { error: "not found" });
  }

  attach(req, res, url) {
    res.writeHead(200, { "content-type": "text/event-stream", "cache-control": "no-cache", connection: "keep-alive", "x-accel-buffering": "no" });
    res.write(": openskydive channel\n\n");
    const b = { id: ++this.ids, client: (url.searchParams.get("client") || "MCP agent").slice(0, 60), write: (m) => res.write(`data: ${JSON.stringify(m)}\n\n`) };
    this.bridges.push(b);
    this.rt.log?.(`channel attach ${b.id} ${b.client}`);
    for (const w of [...this.waiters]) w(b);
    this.touch();
    const beat = setInterval(() => { res.write(": ping\n\n"); this.touch(); }, BEAT_MS).unref();
    req.on("close", () => {
      clearInterval(beat);
      this.bridges = this.bridges.filter((x) => x !== b);
      if (!this.bridges.length) {
        this.lastDetach = Date.now();
        this.orphaned();
      }
      this.rt.log?.(`channel detach ${b.id} ${b.client}`);
    });
  }

  async call(name, args) {
    if (!CHANNEL_TOOLS.some((t) => t.name === name)) return { content: [{ type: "text", text: `unknown tool ${name}` }], isError: true };
    const active = this.runs.active instanceof DelegateRun ? this.runs.active : null;
    const run = name === "reply" ? this.runs.runs.get(String(args.run_id ?? "")) ?? active : active && !active.result ? active : null;
    if (run instanceof DelegateRun) return run.call(name, args);
    if (name === "reply") return { content: [{ type: "text", text: "No such command-bar task; nothing was shown." }], isError: true };
    if (name === "open_app") return this.run({ id: "direct", instruction: "", emit: () => {} }).open(args);
    return this.rt.call(name, args, CLIENT);
  }
}
