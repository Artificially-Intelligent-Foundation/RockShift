// Agent memory: recent work of every thread (local time, instruction, key details, answer and state),
// the current thread's observations and archived observations of earlier threads. Key details come
// from memory-facts.js (sites, searches, typed text, menus); raw clicks and scrolls are not kept.
// The planner gets recent entries, keyword/time matches, and on demand the closest entries found by
// an embedding model (src/agent/embeddings.js), so older work is loaded only when it matches.
import { existsSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join } from "node:path";
import { clip, factsOf, detailsOf } from "./memory-facts.js";
import { EmbeddingClient, cosine } from "./embeddings.js";

export const MEMORY_RUNS = 200;
export const ARCHIVED_THREADS = 20;
const RECENT_IN_PROMPT = 10;
const ANSWER_CHARS = 400;

const pad = (n) => String(n).padStart(2, "0");
export function localStamp(ms) {
  const d = new Date(ms);
  if (Number.isNaN(d.getTime())) return "";
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

const sameWords = (a, b) => String(a ?? "").trim().toLowerCase().replace(/\s+/g, " ") === String(b ?? "").trim().toLowerCase().replace(/\s+/g, " ");

export function formatRun(r) {
  const when = r?.at ? `${localStamp(r.at)} ` : "";
  const facts = detailsOf(r).join("; ");
  const done = r?.state === "stopped" ? "(stopped by the user)" : `${r?.ok ? "" : "(not finished) "}${clip(r?.answer, 240)}`;
  return `- ${when}"${clip(r?.instruction, 200)}"${facts ? ` [${clip(facts, 320)}]` : ""} -> ${done}`;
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
    const hay = [r?.instruction, r?.answer, ...detailsOf(r), ...(r?.apps ?? [])].join(" ").toLowerCase();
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
      if (!kws.some((k) => line.toLowerCase().includes(k))) continue;
      out.push(clip(`${date ? `${date} ` : ""}${trim}`, 220));
      if (out.length >= 6) return out;
    }
  }
  return out;
}

/** Recent work, keyword/time matches and archived notes appended to the planner's system prompt. */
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

/** Semantic matches found with the embedding model; loaded only when a task starts. */
export async function embeddingContext(memory, current, past = []) {
  if (!memory || !current) return "";
  try {
    const all = Array.isArray(past) ? past : (typeof past?.load === "function" ? past.load() : []);
    const recent = all.filter((r) => !sameWords(r?.instruction, current)).slice(-RECENT_IN_PROMPT);
    const exclude = new Set(recent.map(runKey));
    for (const r of recallRuns(memory, current, exclude)) exclude.add(runKey(r));
    const found = await memory.semanticRecall(current, exclude);
    return found.length ? `\n\nRelated earlier tasks:\n${found.map(formatRun).join("\n")}` : "";
  } catch {
    return "";
  }
}

const encodeVec = (a) => Buffer.from(new Float32Array(a).buffer).toString("base64");
const decodeVec = (s) => {
  const b = Buffer.from(s, "base64");
  return Array.from(new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength)));
};
const embedText = (r) => clip([r?.instruction, ...detailsOf(r), r?.answer ? `Result: ${clip(r.answer, 200)}` : ""].filter(Boolean).join(". "), 800);

/** Persistent agent memory in agent-memory.json, with an embedding index beside it. */
export class AgentMemory {
  constructor(dir, { embedding } = {}) {
    this.file = join(dir, "agent-memory.json");
    this.vectorsFile = join(dir, "agent-memory-vectors.json");
    this.embedding = typeof embedding === "function" ? new EmbeddingClient(embedding) : null;
  }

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
    const { facts, apps } = factsOf(run);
    const stamped = run.thread?.log ? run.thread.log.map((m) => m?.meta).filter((k) => k?.run === run.id && k.at).map((k) => k.at) : [];
    const at = run.stats?.started ?? (stamped.length ? Math.min(...stamped) : null) ?? run.thread?.lastActive ?? Date.now();
    const entry = {
      at: new Date(at).toISOString(),
      instruction: said.join(" / "),
      ...(facts.length && { facts }),
      ...(apps.length && { apps }),
      answer: String(run.result.text ?? "").slice(0, ANSWER_CHARS),
      ok: run.result.ok,
      state: run.result.state,
      ...(run.threadId && { thread: run.threadId }),
    };
    const v = this.read();
    this.write({ ...v, runs: [...(v.runs ?? []), entry].slice(-MEMORY_RUNS) });
  }

  readVectors() {
    try {
      if (!existsSync(this.vectorsFile)) return { model: null, vectors: {} };
      const v = JSON.parse(readFileSync(this.vectorsFile, "utf8"));
      return { model: v?.model ?? null, vectors: v?.vectors && typeof v.vectors === "object" ? v.vectors : {} };
    } catch {
      return { model: null, vectors: {} };
    }
  }

  writeVectors(model, vectors) {
    try { writeFileSync(this.vectorsFile, JSON.stringify({ model, vectors })); } catch { /* memory still works without vectors */ }
  }

  /** Closest older runs by embedding similarity; lazily embeds missing runs and keeps the index. */
  async semanticRecall(query, exclude = new Set()) {
    if (!this.embedding || !query?.trim()) return [];
    const all = this.load();
    const candidates = all.filter((r) => !exclude.has(runKey(r)));
    if (!candidates.length) return [];
    const q = await this.embedding.embed([query]);
    if (!q) return [];
    let store = this.readVectors();
    if (store.model !== q.model) store = { model: q.model, vectors: {} };
    const missing = candidates.filter((r) => !store.vectors[runKey(r)]);
    for (let i = 0; i < missing.length; i += 32) {
      const batch = missing.slice(i, i + 32);
      const out = await this.embedding.embed(batch.map(embedText));
      if (!out || out.model !== store.model) break;
      batch.forEach((r, k) => { store.vectors[runKey(r)] = encodeVec(out.vectors[k]); });
    }
    const keys = new Set(all.map(runKey));
    for (const k of Object.keys(store.vectors)) if (!keys.has(k)) delete store.vectors[k];
    this.writeVectors(store.model, store.vectors);
    const scored = [];
    for (const r of candidates) {
      const enc = store.vectors[runKey(r)];
      if (!enc) continue;
      const sim = cosine(q.vectors[0], decodeVec(enc));
      if (sim >= 0.2) scored.push({ r, sim });
    }
    scored.sort((a, b) => b.sim - a.sim);
    return scored.slice(0, 4).map((x) => x.r);
  }

  reset() {
    rmSync(this.file, { force: true });
    rmSync(this.vectorsFile, { force: true });
  }
}

export { detailsOf };
