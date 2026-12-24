// Agent memory: the recent work of every thread (local time, instruction, actions taken, answer and
// state), the current thread's observations, and archived observations of earlier threads. Runs are
// capped; the planner gets the newest entries with timestamps and actions, plus older entries and
// observation lines that match the new request by words or time ("the polko website we did last night").
import { existsSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join } from "node:path";
import { meta } from "./projection.js";

export const MEMORY_RUNS = 200;
export const ARCHIVED_THREADS = 20;
const RECENT_IN_PROMPT = 20;
const ANSWER_CHARS = 1000;
const READ_ONLY = new Set(["observe", "wait_for", "product_docs"]);

const clip = (s, n) => {
  const t = String(s ?? "").replace(/\s+/g, " ").trim();
  return t.length > n ? `${t.slice(0, n - 1)}…` : t;
};

/** One tool call as a short action line: the app, what was asked for, and the target. */
export function summarizeAction(name, args = {}) {
  const app = args?.app ? String(args.app) : "";
  if (name === "open_app") {
    const bits = [app, args.url && `url=${args.url}`, args.search && `search="${clip(args.search, 60)}"`, args.file && `file=${args.file}`].filter(Boolean);
    return clip(`open_app ${bits.join(" ")}`, 180);
  }
  if (name === "act" && Array.isArray(args.steps)) {
    const steps = args.steps.slice(0, 4).map((s) => [
      s?.action, s?.element !== undefined && `#${s.element}`, s?.ref, s?.text && `"${clip(s.text, 40)}"`,
      s?.url && `url=${s.url}`, s?.search && `search="${clip(s.search, 40)}"`,
    ].filter(Boolean).join(" ")).join(", ");
    return clip(`act ${app} ${steps}${args.steps.length > 4 ? ", …" : ""}`.trim(), 180);
  }
  const bits = [];
  for (const k of ["element", "description", "text", "key", "option", "url", "search", "file", "direction", "pages"]) {
    const v = args?.[k];
    if (v === undefined || v === null || v === "") continue;
    bits.push(k === "text" || k === "description" ? `"${clip(v, 60)}"` : String(v));
  }
  if (!bits.length && args && Object.keys(args).length) bits.push(clip(JSON.stringify(args), 100));
  return clip(`${name}${app ? ` ${app}` : ""}${bits.length ? ` ${bits.join(" ")}` : ""}`, 180);
}

/** The actions a run took, read from its thread log entries tagged with the run id. */
export function actionsOf(run) {
  const log = run?.thread?.log;
  if (!Array.isArray(log)) return [];
  const results = new Map();
  for (const m of log) {
    const k = meta(m);
    if (k.run !== run.id || m.role !== "tool" || !m.tool_call_id) continue;
    results.set(m.tool_call_id, String(m.content ?? ""));
  }
  const out = [];
  for (const m of log) {
    const k = meta(m);
    if (k.run !== run.id || m.role !== "assistant") continue;
    for (const c of m.tool_calls ?? []) {
      const name = c?.function?.name;
      if (!name || READ_ONLY.has(name)) continue;
      let args = {};
      try { args = JSON.parse(c.function.arguments || "{}"); } catch { /* keep empty args */ }
      const res = results.get(c.id) ?? "";
      out.push({
        at: new Date(k.at ?? Date.now()).toISOString(),
        tool: name,
        app: String(args?.app ?? ""),
        summary: summarizeAction(name, args),
        ok: !/^(error|failed|cancelled|pending)/i.test(res.trim()),
      });
    }
  }
  return out;
}

const pad = (n) => String(n).padStart(2, "0");
export function localStamp(ms) {
  const d = new Date(ms);
  if (Number.isNaN(d.getTime())) return "";
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

const sameWords = (a, b) => String(a ?? "").trim().toLowerCase().replace(/\s+/g, " ") === String(b ?? "").trim().toLowerCase().replace(/\s+/g, " ");

export function formatRun(r) {
  const when = r?.at ? `${localStamp(r.at)} ` : "";
  const acts = Array.isArray(r?.actions) ? r.actions.map((a) => `${a.summary}${a.ok === false ? " (failed)" : ""}`).join("; ") : "";
  const done = r?.state === "stopped" ? "(stopped by the user)" : `${r?.ok ? "" : "(not finished) "}${clip(r?.answer, 240)}`;
  return `- ${when}"${clip(r?.instruction, 200)}"${acts ? ` [${clip(acts, 360)}]` : ""} -> ${done}`;
}

const STOP = new Set([
  "the", "and", "for", "with", "please", "open", "website", "last", "night", "yesterday", "previous", "again", "that", "this",
  "what", "about", "from", "have", "did", "was", "were", "you", "your", "our", "here", "there", "thing", "things", "remember",
  "remind", "earlier", "before", "site", "page", "browser",
  "上次", "昨晚", "昨天", "昨夜", "打开", "网站", "请", "帮我", "我们", "之前", "那个", "一下", "记得", "网页", "页面",
]);

function keywords(text) {
  const s = String(text ?? "").toLowerCase();
  const out = new Set();
  for (const w of s.split(/[^\p{L}\p{N}_./:-]+/u)) {
    const t = w.replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/gu, "");
    if (t.length >= 3 && !STOP.has(t) && !/^\d+$/.test(t)) out.add(t);
  }
  for (const run of s.match(/[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}]{2,}/gu) ?? []) {
    for (let i = 0; i + 2 <= run.length; i++) {
      const b = run.slice(i, i + 2);
      if (!STOP.has(b)) out.add(b);
    }
  }
  return [...out];
}

function timeWindow(instruction, now = new Date()) {
  const s = String(instruction ?? "").toLowerCase();
  const dayStart = (d) => { const x = new Date(d); x.setHours(0, 0, 0, 0); return x.getTime(); };
  const today = dayStart(now);
  const prev = new Date(now);
  prev.setDate(prev.getDate() - 1);
  const yStart = dayStart(prev);
  if (/last night|last evening|昨晚|昨天晚上|昨夜/.test(s)) return { start: yStart + 17 * 3600000, end: today + 6 * 3600000 };
  if (/yesterday|昨天/.test(s)) return { start: yStart, end: today };
  if (/last week|上周|上星期/.test(s)) return { start: today - 6 * 86400000, end: today + 86400000 };
  return null;
}

const runKey = (r) => `${r?.at ?? ""}|${r?.instruction ?? ""}`;

function recallRuns(memory, current, exclude) {
  const kws = keywords(current);
  const win = timeWindow(current);
  if (!kws.length && !win) return [];
  const runs = typeof memory?.load === "function" ? memory.load() : (Array.isArray(memory) ? memory : []);
  const scored = [];
  for (const r of runs) {
    if (exclude.has(runKey(r))) continue;
    const at = Date.parse(r?.at ?? "");
    const inWin = !!win && Number.isFinite(at) && at >= win.start && at <= win.end;
    const hay = [r?.instruction, r?.answer, ...(r?.actions ?? []).map((a) => a.summary), ...(r?.apps ?? [])].join(" ").toLowerCase();
    const hits = kws.filter((k) => hay.includes(k)).length;
    if (!hits && !inWin) continue;
    const recency = Number.isFinite(at) ? Math.max(0, 1 - (Date.now() - at) / (30 * 86400000)) : 0;
    scored.push({ r, score: hits * 4 + (inWin ? 3 : 0) + recency });
  }
  scored.sort((a, b) => b.score - a.score || String(b.r?.at ?? "").localeCompare(String(a.r?.at ?? "")));
  return scored.slice(0, 5).map((x) => x.r);
}

function archivedNotes(memory, current) {
  const kws = keywords(current);
  if (!kws.length || typeof memory?.loadArchived !== "function") return [];
  const out = [];
  for (const t of memory.loadArchived().slice().reverse()) {
    let date = "";
    for (const line of String(t?.observations ?? "").split("\n")) {
      const trim = line.trim();
      if (trim.startsWith("Date:")) { date = trim; continue; }
      if (!trim.startsWith("*") && !trim.startsWith("->")) continue;
      const low = line.toLowerCase();
      if (!kws.some((k) => low.includes(k))) continue;
      out.push(clip(`${date ? `${date} ` : ""}${trim}`, 220));
      if (out.length >= 6) return out;
    }
  }
  return out;
}

/** The memory section appended to the planner's system prompt (empty when there is none). */
export function memoryContext(past = [], current = "", memory = null) {
  const all = Array.isArray(past) ? past : (typeof past?.load === "function" ? past.load() : []);
  const runs = all.filter((r) => !current || !sameWords(r?.instruction, current));
  const recent = runs.slice(-RECENT_IN_PROMPT);
  const parts = [];
  if (recent.length) {
    parts.push("Recent tasks, newest last (context only: an answer is what was said then, not the screen now; do not redo them unless asked. What blocked them, such as a locked screen or a missing window, may have changed since: look again with a tool before you answer from them):\n" +
      recent.map(formatRun).join("\n"));
  }
  if (memory) {
    const exclude = new Set(recent.map(runKey));
    const recalled = recallRuns(memory, current, exclude);
    if (recalled.length) {
      parts.push("Earlier tasks that may match this request (local time; actions are what was done):\n" +
        recalled.map(formatRun).join("\n"));
    }
    const notes = archivedNotes(memory, current);
    if (notes.length) parts.push("Earlier notes that may match this request:\n" + notes.join("\n"));
  }
  return parts.length ? `\n\n${parts.join("\n\n")}` : "";
}

/** Persistent agent memory in agent-memory.json. */
export class AgentMemory {
  constructor(dir) { this.file = join(dir, "agent-memory.json"); }

  read() {
    try { return existsSync(this.file) ? JSON.parse(readFileSync(this.file, "utf8")) : {}; } catch { return {}; }
  }

  write(v) { writeFileSync(this.file, JSON.stringify(v, null, 1)); }

  load() { return this.read().runs ?? []; }

  loadThread() { return this.read().thread ?? null; }

  loadArchived() {
    const v = this.read();
    return Array.isArray(v.threads) ? v.threads.filter((t) => t?.id) : [];
  }

  saveThread(thread) {
    const v = this.read();
    const live = thread ? {
      id: thread.id,
      observations: thread.observations ?? "",
      current_task: thread.currentTask ?? "",
      last_active: new Date(thread.lastActive ?? Date.now()).toISOString(),
    } : null;
    let archived = Array.isArray(v.threads) ? v.threads.filter((t) => t?.id && t.id !== live?.id) : [];
    const old = v.thread;
    if (old?.id && old.id !== live?.id && !archived.some((t) => t.id === old.id)) archived.push(old);
    archived = archived.slice(-ARCHIVED_THREADS);
    const next = { ...v, ...(live ? { thread: live } : {}) };
    if (archived.length) next.threads = archived; else delete next.threads;
    this.write(next);
  }

  remember(run) {
    if (!run?.result) return;
    const said = run.said ?? [run.instruction];
    const actions = actionsOf(run);
    const apps = [...new Set([...(run.appsUsed ?? []), ...actions.map((a) => a.app).filter(Boolean)])];
    const stamped = (run.thread?.log ?? []).map((m) => meta(m)).filter((k) => k.run === run.id && k.at).map((k) => k.at);
    const at = run.stats?.started ?? (stamped.length ? Math.min(...stamped) : null) ?? run.thread?.lastActive ?? Date.now();
    const entry = {
      at: new Date(at).toISOString(),
      instruction: said.join(" / "),
      ...(actions.length && { actions }),
      ...(apps.length && { apps }),
      answer: String(run.result.text ?? "").slice(0, ANSWER_CHARS),
      ok: run.result.ok,
      state: run.result.state,
      ...(run.threadId && { thread: run.threadId }),
    };
    const v = this.read();
    this.write({ ...v, runs: [...(v.runs ?? []), entry].slice(-MEMORY_RUNS) });
  }

  reset() { rmSync(this.file, { force: true }); }
}
