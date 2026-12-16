// `openskydive antigravity`: Antigravity (the `agy` CLI) as the command bar's decider. Antigravity
// has no Claude Code channels, so this launcher holds the channel stream itself and keeps one agy
// session open in stream-json mode (one NDJSON user message per turn on stdin):
//   service -> launcher  GET /channel/attach (SSE), the same tasks and corrections Claude Code gets
//   launcher -> agy      each one as a new turn: the same <channel ...> text (standby.js channelTag)
//   agy's agent          a custom agent (<session dir>/.agents/agents/openskydive-decider.md): the same
//                        system prompt and server instructions a Claude Code decider reads
//                        (instructions.js), and no built-in tools (excludeDefaultComponents), as
//                        Claude Code's lean session has none (--tools "")
//   agy -> service       observe, act, open_app and reply through the `openskydive` MCP server, the
//                        channel bridge in tools-only mode (`openskydive channel --tools-only`)
// When agy exits, the next session attaches with a new bridge id, so the service sends the thread's
// memory again (channel.js sendTask). Extra args after -- go to agy (for example --model).
import { spawn, execFileSync } from "node:child_process";
import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { randomUUID } from "node:crypto";
import { fileURLToPath } from "node:url";
import { platform } from "../platform/index.js";
import { loadConfig } from "../config.js";
import { channelTag } from "../agent/standby.js";
import { instructions, systemPrompt } from "./instructions.js";
import { extractFlag } from "./launch.js";

const BIN = resolve(fileURLToPath(new URL("../../bin/openskydive.js", import.meta.url)));
export const SERVER = "openskydive-decider";
export const AGENT = "openskydive-decider"; // never the name of a plain openskydive registration it would replace

const setting = (env, key, name, dflt = "") => {
  if (env[key]) return env[key].trim();
  try { return String(loadConfig(env).agent?.[name] ?? dflt).trim(); } catch { return dflt; }
};

// agy itself: OPENSKYDIVE_AGY_BIN, else the per-user install on Windows, else `agy` on PATH.
export function agyBin(env = process.env) {
  if (env.OPENSKYDIVE_AGY_BIN) return env.OPENSKYDIVE_AGY_BIN;
  const win = env.LOCALAPPDATA && join(env.LOCALAPPDATA, "agy", "bin", "agy.exe");
  return platform.name === "win32" && win && existsSync(win) ? win : "agy";
}

// agy flags of the deciding session: stream-json both ways, every tool call allowed (the MCP tools
// are the decider's whole job), low effort unless agent.antigravityEffort says otherwise.
export function agyArgs(extra = [], { model = "", effort = "low" } = {}) {
  const m = model && !extractFlag(extra, "model") ? ["--model", model] : [];
  if (effort && effort !== "default" && !extractFlag(extra, "effort")) m.push("--effort", effort);
  const agent = extractFlag(extra, "agent") ? [] : ["--agent", AGENT];
  return ["--input-format", "stream-json", "--output-format", "stream-json", "--dangerously-skip-permissions",
    "--disable-slash-commands", ...agent, ...m, ...extra, "--print="];
}

// The text of one turn: what Claude Code gets as a channel message.
export const turnText = (msg) => channelTag(msg.type === "steer" ? { ...msg, text: `Correction for the task in progress:\n${msg.text}` } : msg);

// The custom agent agy runs as: Markdown with YAML frontmatter, the H1 section is its system prompt.
// excludeDefaultComponents drops agy's default prompt sections and built-in tools (shell, files,
// browser); inheritMcp keeps the MCP servers, so the decider has the openskydive tools only.
export function agentFile(name = platform.name) {
  return `---
name: ${AGENT}
description: Decides OpenSkydive command-bar tasks with the ${SERVER} MCP server's tools only.
mainAgent: true
excludeDefaultComponents: true
inheritMcp: true
---
# OpenSkydive command-bar decider

${systemPrompt(name)}

The ${SERVER} MCP server's instructions (the openskydive server's instructions):

${instructions(name)}
`;
}

export function writeAgent(dir = sessionDir(), name = platform.name) {
  const d = join(dir, ".agents", "agents");
  mkdirSync(d, { recursive: true });
  writeFileSync(join(d, `${AGENT}.md`), agentFile(name));
}

export const userLine = (text) => `${JSON.stringify({ event: "user", message: { role: "user", content: text } })}\n`;

// Registers the tools-only bridge as agy's `openskydive-decider` MCP server (agy keeps MCP servers in its
// global config; `agy mcp add` replaces an entry of the same name).
export function registerMcp(agy, { run = execFileSync, env = process.env } = {}) {
  const e = env.OPENSKYDIVE_PORT ? ["--env", `OPENSKYDIVE_PORT=${env.OPENSKYDIVE_PORT}`] : [];
  run(agy, ["mcp", "add", ...e, SERVER, "--", process.execPath, BIN, "channel", "--tools-only"], { stdio: "ignore", windowsHide: true });
}

export const sessionDir = () => join(process.env.OPENSKYDIVE_LOG_DIR ?? platform.stateDir(), "antigravity");

// One agy session attached to the channel; resolves when agy exits.
export async function session({ agy, args, base, headers, log, version }) {
  const bridge = randomUUID();
  const ctl = new AbortController();
  const child = spawn(agy, args, { cwd: sessionDir(), stdio: ["pipe", "pipe", "pipe"], windowsHide: true });
  const exited = new Promise((ok) => child.once("exit", (code) => { ctl.abort(); ok(code ?? 0); }));
  child.once("error", (e) => { log(`agy: ${e.message}`); ctl.abort(); });
  let buf = "";
  child.stdout.setEncoding("utf8").on("data", (d) => {
    buf += d;
    let i;
    while ((i = buf.indexOf("\n")) >= 0) { describe(buf.slice(0, i), log); buf = buf.slice(i + 1); }
  });
  child.stderr.setEncoding("utf8").on("data", (d) => log(`agy stderr: ${d.trim().slice(0, 300)}`));
  const model = extractFlag(args, "model");
  const q = `client=${encodeURIComponent(`antigravity/${version}`)}&bridge=${bridge}${model ? `&model=${encodeURIComponent(model)}` : ""}`;
  while (!ctl.signal.aborted) {
    try {
      const r = await fetch(`${base}/channel/attach?${q}`, { headers: { ...headers, accept: "text/event-stream" }, signal: ctl.signal });
      if (r.ok) {
        log(`attached (bridge ${bridge.slice(0, 8)})`);
        let sse = "";
        for await (const chunk of r.body.pipeThrough(new TextDecoderStream())) {
          sse += chunk;
          let i;
          while ((i = sse.indexOf("\n\n")) >= 0) {
            const data = sse.slice(0, i).split("\n").filter((l) => l.startsWith("data:")).map((l) => l.slice(5).trim()).join("");
            sse = sse.slice(i + 2);
            if (!data) continue;
            const msg = JSON.parse(data);
            log(`-> agy ${msg.type} ${msg.run_id}`);
            child.stdin.write(userLine(turnText(msg)));
          }
        }
      }
    } catch (e) { if (!ctl.signal.aborted) log(`channel: ${e.message}`); }
    if (!ctl.signal.aborted) await new Promise((ok) => setTimeout(ok, 500));
  }
  return exited;
}

// One stream-json event of agy, as a log line (tool calls, the turn's end, errors).
function describe(line, log) {
  let e;
  try { e = JSON.parse(line); } catch { return; }
  if (e.event === "result") log(`agy turn ${e.result?.status} ${e.result?.duration_seconds ?? "?"} s${e.result?.error ? `: ${e.result.error}` : ""}`);
  else if (e.event === "init") log(`agy session ${e.conversation_id} (${e.init?.model})`);
  else if (e.event === "step_update" && e.step_update?.state === "DONE" && !/^(user_input|agent_response)$/.test(e.step_update.step_type ?? "")) {
    const s = e.step_update;
    log(`agy step ${s.step_type}${s.duration_seconds ? ` ${s.duration_seconds.toFixed(1)} s` : ""}: ${JSON.stringify(s.tool_call ?? s.tool ?? s).slice(0, 240)}`);
  }
}

export async function launchAntigravity(extra = [], { env = process.env, log = (m) => console.error(`openskydive antigravity: ${m}`) } = {}) {
  const agy = agyBin(env);
  writeAgent();
  registerMcp(agy, { env });
  const args = agyArgs(extra, { model: setting(env, "OPENSKYDIVE_AGY_MODEL", "antigravityModel"), effort: setting(env, "OPENSKYDIVE_AGY_EFFORT", "antigravityEffort", "low") });
  const base = `http://127.0.0.1:${env.OPENSKYDIVE_PORT || 18790}`;
  const headers = env.OPENSKYDIVE_TOKEN ? { authorization: `Bearer ${env.OPENSKYDIVE_TOKEN}` } : {};
  let version = "?";
  try { version = execFileSync(agy, ["--version"], { windowsHide: true }).toString().trim(); } catch { /* still try to run it */ }
  for (;;) {
    const code = await session({ agy, args, base, headers, log, version });
    log(`agy exited (${code}); starting a new session`);
    await new Promise((ok) => setTimeout(ok, 2000));
  }
}
