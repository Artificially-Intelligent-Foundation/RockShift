#!/usr/bin/env node
// Runs a voice test set (make.js) through realtime audio's listener: each scenario's lines stream in real time,
// 40 ms at a time with silence between them, into WS /agent/audio on an in-process server with a fake run
// manager, so Gemini Live decides start, steer, stop or nothing and nothing touches the desktop. Needs the Gemini
// Live key of the config (docs/voice-realtime.md). Prints accuracy and end-of-speech-to-dispatch latency per set.
//   node bench/voice/run.js <set dir> [--only <set name part>] [--reps <n>] [--gap <ms>] [--parallel <n>] [--json <file>]
import { createServer } from "node:http";
import { readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { audioUpgrade } from "../../src/agent/audio.js";
import { connectWebSocket } from "../../src/voice/ws.js";
import { loadConfig } from "../../src/config.js";

const arg = (n, d) => { const i = process.argv.indexOf(`--${n}`); return i > 0 ? process.argv[i + 1] : d; };
const dir = resolve(process.argv[2] ?? "");
const manifest = JSON.parse(readFileSync(join(dir, "manifest.json"), "utf8"));
const GAP = Number(arg("gap", 2500)); // silence after each line, so its dispatch lands before the next line
const CHUNK = 1280; // 40 ms of PCM16 at 16 kHz
const providers = loadConfig(process.env).providers;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Where speech ends in a line, in ms: the last 40 ms chunk well above the line's own floor (a room recording
// carries room noise before and after the voice).
function speechEnd(data) {
  const levels = [];
  for (let i = 0; i + 2 <= data.length; i += CHUNK) {
    const c = data.subarray(i, Math.min(i + CHUNK, data.length));
    let sum = 0;
    for (let j = 0; j + 1 < c.length; j += 2) { const x = c.readInt16LE(j); sum += x * x; }
    levels.push(Math.sqrt(sum / (c.length >> 1)));
  }
  const floor = [...levels].sort((a, b) => a - b)[Math.floor(levels.length / 5)];
  const last = levels.findLastIndex((x) => x > Math.max(floor * 4, 60));
  return (last + 1) * 40;
}

function pcm(file) {
  const b = readFileSync(file);
  for (let off = 12; off + 8 <= b.length;) {
    const id = b.toString("ascii", off, off + 4), n = b.readUInt32LE(off + 4);
    if (id === "data") return b.subarray(off + 8, off + 8 + n);
    off += 8 + n + (n & 1);
  }
  throw new Error(`${file}: no data chunk`);
}

// The run manager as the listener sees it: one task at a time, nothing executed.
function fakeRuns() {
  const subs = new Set();
  return {
    rt: { cfg: { providers, agent: {} } }, seq: 0, active: null, n: 0,
    subscribe(fn) { subs.add(fn); return () => subs.delete(fn); },
    publish(e) { for (const s of subs) s({ seq: ++this.seq, ...e }); },
    provider() { throw new Error("no planner in the voice bench"); },
    start(text) { this.active = { id: `run${++this.n}`, instruction: text, said: [text] }; this.publish({ type: "status", state: "planning", run_id: this.active.id }); return this.active; },
    steer(id, text) { if (this.active.result) return this.start(text); this.active.said.push(text); return this.active; },
    stop(id) { this.active.result = { text: "Stopped." }; this.publish({ type: "final", run_id: id }); return this.active; },
  };
}

async function scenario(set, s) {
  const http = createServer();
  const sockets = [];
  http.on("upgrade", (req, socket) => { sockets.push(socket); audioUpgrade(req, socket, new URL(req.url, "http://x"), fakeRuns()); });
  await new Promise((r) => http.listen(0, "127.0.0.1", r));
  const ws = await connectWebSocket(`ws://127.0.0.1:${http.address().port}/agent/audio`);
  const got = [];
  ws.on("message", (m) => got.push({ ...JSON.parse(m), at: Date.now() }));
  let speaking = null;
  const quiet = setInterval(() => { if (!speaking) ws.sendBinary(Buffer.alloc(CHUNK)); }, 40);
  const lines = [];
  try {
    for (let i = 0; i < 200 && !got.some((v) => v.type === "ready" || v.type === "error"); i++) await sleep(50);
    const error = got.find((v) => v.type === "error");
    if (error) throw new Error(error.error);
    for (const step of s.steps) {
      const data = pcm(join(dir, step.file));
      const from = Date.now();
      speaking = step;
      for (let i = 0, t = from; i < data.length; i += CHUNK, t += 40) { ws.sendBinary(data.subarray(i, i + CHUNK)); await sleep(Math.max(0, t + 40 - Date.now())); }
      speaking = null;
      const ended = from + speechEnd(data);
      await sleep(GAP);
      const window = got.filter((v) => v.at >= from && v.at < Date.now());
      const d = window.find((v) => v.type === "dispatch");
      const action = d ? (d.action === "continue" ? "steer" : d.action) : "none";
      // The listener must not translate: what it sends is in the language that was spoken.
      const kept = d?.text == null || (s.lang === "zh") === /\p{Script=Han}/u.test(d.text);
      lines.push({ set: set.name, scenario: s.id, text: step.text, expect: step.expect, action, ok: action === step.expect, kept,
        sent: d?.text ?? null, heard: window.filter((v) => v.type === "transcript" && v.final).map((v) => v.text).join(" ") || null,
        ms: d ? d.at - ended : null });
    }
  } finally {
    clearInterval(quiet);
    ws.close();
    for (const x of sockets) x.destroy();
    http.close();
  }
  return lines;
}

const sets = manifest.sets.filter((s) => !arg("only") || s.name.includes(arg("only")));
const reps = Number(arg("reps", 1)); // each scenario this many times, each in its own session
const jobs = sets.flatMap((set) => Array.from({ length: reps }, () => set.scenarios).flat().map((s) => () => scenario(set, s).catch((e) => s.steps.map((step) => ({ set: set.name, scenario: s.id, text: step.text, expect: step.expect, action: "error", ok: false, error: e.message })))));
const results = [];
const parallel = Number(arg("parallel", 6));
await Promise.all(Array.from({ length: parallel }, async () => { while (jobs.length) results.push(...await jobs.shift()()); }));

const median = (xs) => { const v = xs.filter((x) => x != null).sort((a, b) => a - b); return v.length ? v[Math.floor(v.length / 2)] : null; };
console.log("| set | correct | language kept | missed or wrong | median ms | max ms |\n|---|---|---|---|---|---|");
for (const set of sets) {
  const r = results.filter((x) => x.set === set.name);
  const ms = r.filter((x) => x.ok).map((x) => x.ms);
  const sent = r.filter((x) => x.sent);
  console.log(`| ${set.name} | ${r.filter((x) => x.ok).length}/${r.length} | ${sent.filter((x) => x.kept).length}/${sent.length} | ${r.filter((x) => !x.ok).map((x) => `${x.scenario}: "${x.text}" ${x.expect}→${x.action}`).join("; ") || "none"} | ${median(ms) ?? "-"} | ${Math.max(...ms.filter((x) => x != null), 0) || "-"} |`);
}
if (arg("json")) writeFileSync(arg("json"), JSON.stringify(results, null, 2));
process.exit(results.every((x) => x.ok && x.kept !== false) ? 0 : 1);
