#!/usr/bin/env node
// Public summary of the recorded comparison (OpenSkydive / Skydive / Freefall, ten scenarios), for
// bench/site-everyday.js.
//
//   node bench/compare-video/summary.js --base <dir> --round <n>=<dir>... --out <summary.json>
//
// --base is the first round's results dir: Skydive's and Freefall's takes come from it. Each --round
// is one OpenSkydive round (the last one is the current result; earlier ones give the history). The
// kept take of a scenario and tool is the newest row that is not discarded (lib/results.js latest).
// Discarded takes are listed with a reason category, never the free-text note, which can name what
// was on the screen. No path, host or account name leaves this file: takes are named by
// <scenario>-<tool>.
import { readFileSync, writeFileSync } from "node:fs";
import { cpus, totalmem } from "node:os";
import { latest, readRows } from "./lib/results.js";
import { SCENARIOS } from "./scenarios/index.js";
import { run } from "./lib/sh.js";

const TOOLS = ["osd", "skydive", "freefall"];
// Reason categories for discarded takes, first match wins.
const WHY = [
  ["voice", /voice phrase|dictated|voice key/i],
  ["privacy", /privacy|personal|private/i],
  ["usage_pause", /usage/i],
  ["screen_locked", /screen locked/i],
  ["setup", /safety checker|fixture|consent|first-run|old fixture|configured/i],
  ["input", /typ|Return|keys went|transcription|text replacement|prompt/i],
  ["stray_window", /window|panel|dialog|in frame|in the region|Chrome|bar open/i],
];
const why = (s) => WHY.find(([, re]) => re.test(s ?? ""))?.[0] ?? "harness";

function take(r) {
  return {
    scenario: r.scenario, tool: r.tool, pass: !!r.pass, ms: r.ms ?? null, readback_ms: r.readback_ms ?? null,
    readback_ms_max: r.readback_ms_max ?? null, timeout_s: r.timeout_s ?? null, version: r.version ?? null,
    model: r.model ?? null, speech_ms: r.speech_ms ?? null, started_at: r.started_at ?? null,
    detail: r.pass ? null : String(r.detail ?? "").replace(/\/Users\/[^\s,;]*/g, "<path>").slice(0, 200),
    take: `${r.scenario}-${r.tool}`,
  };
}

async function main() {
  const args = process.argv.slice(2);
  const all = (n) => args.flatMap((a, i) => (args[i - 1] === n ? [a] : []));
  const base = all("--base")[0], out = all("--out")[0];
  const rounds = all("--round").map((s) => { const [n, dir] = s.split("="); return { n: Number(n), dir }; }).sort((a, b) => a.n - b.n);
  if (!base || !out || !rounds.length) { console.error("usage: summary.js --base <dir> --round <n>=<dir>... --out <summary.json>"); return 2; }
  const ids = SCENARIOS.map((s) => s.id);
  const baseRows = readRows(base), keptBase = latest(baseRows);
  const history = rounds.map(({ n, dir }) => {
    const kept = latest(n === 1 ? baseRows : readRows(dir));
    const rows = ids.map((id) => kept[id]?.osd).filter(Boolean);
    return { round: n, versions: [...new Set(rows.map((r) => r.version))], models: [...new Set(rows.map((r) => r.model))],
      passes: rows.filter((r) => r.pass).length, takes: rows.length, results: Object.fromEntries(rows.map((r) => [r.scenario, { pass: !!r.pass, ms: r.ms }])) };
  });
  const cur = rounds.at(-1), curRows = cur.n === 1 ? baseRows : readRows(cur.dir), keptCur = latest(curRows);
  const results = ids.flatMap((id) => TOOLS.map((t) => (t === "osd" ? keptCur[id]?.osd : keptBase[id]?.[t])).filter(Boolean).map(take));
  const discarded = [...baseRows.filter((r) => r.tool !== "osd" || cur.n === 1), ...(cur.n === 1 ? [] : curRows)]
    .filter((r) => r.discarded && ids.includes(r.scenario))
    .map((r) => ({ scenario: r.scenario, tool: r.tool, category: why(r.discarded), recorded: !!r.file }));
  const tools = Object.fromEntries(TOOLS.map((t) => {
    const r = results.find((x) => x.tool === t);
    return [t, { version: r?.version, model: r?.model, recorded: [...new Set(results.filter((x) => x.tool === t).map((x) => x.started_at?.slice(0, 10)))] }];
  }));
  const instructions = Object.fromEntries(SCENARIOS.map((s) => [s.id, s.instruction]));
  const sw = (k) => run("sw_vers", [k]).catch(() => null);
  const environment = { macos: await sw("-productVersion"), macos_build: await sw("-buildVersion"), chip: cpus()[0]?.model ?? null,
    memory_gb: Math.round(totalmem() / 2 ** 30), node: process.version };
  const scripts_commit = await run("git", ["rev-parse", "HEAD"]).catch(() => null);
  const sum = { round: cur.n, date: results.map((r) => r.started_at).sort().at(-1)?.slice(0, 10), scenarios: ids, instructions,
    tools, environment, scripts_commit, history, results, discarded };
  writeFileSync(out, JSON.stringify(sum, null, 1) + "\n");
  console.log(`wrote ${out}: round ${cur.n}, ${results.length} takes, ${discarded.length} discarded`);
  for (const t of TOOLS) console.log(`  ${t}: ${results.filter((r) => r.tool === t && r.pass).length}/${ids.length}`);
  return 0;
}

main().then((c) => process.exit(c), (e) => { console.error(e.stack || e.message); process.exit(1); });
