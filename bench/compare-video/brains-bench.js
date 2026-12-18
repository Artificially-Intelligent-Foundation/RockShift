#!/usr/bin/env node
// Repeated takes of one OpenSkydive with three brains (drivers/brains.js), and their summary.
//
//   node bench/compare-video/brains-bench.js [--reps 5] [--scenarios calculator,dark-mode]
//        [--brains live,claude,deepseek] [--out <dir>]          -> takes, rows in <out>/results.json
//   node bench/compare-video/brains-bench.js --summary [--since <ISO time>] [--out <dir>]
//        -> <out>/brains-summary.json (method, per scenario x brain stats, scrubbed raw rows)
//
// Each repetition runs every scenario once per brain, the brain order rotated by one each round so
// no brain always goes first. A take is take.js under COMPARE_SET=brains: it queues on the live
// queue, records, and decides pass by the scenario's own readback, never by the model's answer.
// The claude brain needs a Claude Code decider attached (`openskydive claude`); live needs a
// Gemini Live provider with agent.realtime: true (README "One OpenSkydive, three brains").
import { spawnSync } from "node:child_process";
import { writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { outDir, readRows } from "./lib/results.js";

const args = process.argv.slice(2);
const flag = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const list = (n, d) => flag(n, d).split(",").map((s) => s.trim()).filter(Boolean);
const out = outDir(process.argv);
const TAKE = fileURLToPath(new URL("./take.js", import.meta.url));
const BRAINS = ["live", "claude", "deepseek"];

export const median = (xs) => {
  if (!xs.length) return null;
  const s = [...xs].sort((a, b) => a - b), m = s.length >> 1;
  return s.length % 2 ? s[m] : Math.round((s[m - 1] + s[m]) / 2);
};

// A take row as published: no local paths, window names or mask rectangles.
export function scrubTake(r) {
  const home = homedir();
  const clean = (s) => (typeof s === "string" ? s.split(home).join("~") : s);
  return {
    scenario: r.scenario, brain: r.tool, model: r.model, sees_screen_by: r.tool_note, version: r.version,
    instruction: r.instruction, started_at: r.started_at, timeout_s: r.timeout_s,
    pass: r.pass === true, ms: r.pass ? r.ms : null, readback_ms: r.readback_ms ?? null,
    readback: clean(r.detail), failure: clean(r.failure ?? r.error) ?? null,
    turns: r.tool_stats?.turns ?? null, tool_calls: r.tool_stats?.tool_calls ?? null,
    video_frames: r.tool_stats?.video_frames ?? null, dirty_windows: (r.dirty ?? []).length,
  };
}

export function summarize(rows, { since, scenarios, brains = BRAINS } = {}) {
  const runs = rows.filter((r) => brains.includes(r.tool) && !r.rehearsed && (!since || r.started_at >= since)
    && (!scenarios || scenarios.includes(r.scenario))).map(scrubTake);
  const ids = [...new Set(runs.map((r) => r.scenario))];
  const results = ids.flatMap((scenario) => brains.map((brain) => {
    const rs = runs.filter((r) => r.scenario === scenario && r.brain === brain);
    const ok = rs.filter((r) => r.pass), ms = ok.map((r) => r.ms);
    return {
      scenario, brain, model: rs[0]?.model ?? null, runs: rs.length, passes: ok.length,
      success_rate: rs.length ? +(ok.length / rs.length).toFixed(2) : null,
      median_ms: median(ms), min_ms: ms.length ? Math.min(...ms) : null, max_ms: ms.length ? Math.max(...ms) : null,
      median_readback_ms: median(rs.map((r) => r.readback_ms).filter((x) => x != null)),
      median_tool_calls: median(rs.map((r) => r.tool_calls).filter((x) => x != null)),
      median_video_frames: median(rs.map((r) => r.video_frames).filter((x) => x != null)),
    };
  }));
  return { results, runs };
}

function runTakes() {
  const reps = Number(flag("--reps", "5"));
  const scenarios = list("--scenarios", "calculator,dark-mode");
  const brains = list("--brains", BRAINS.join(","));
  const since = new Date().toISOString();
  for (let rep = 0; rep < reps; rep++) {
    const order = brains.map((_, i) => brains[(i + rep) % brains.length]);
    for (const s of scenarios) for (const b of order) {
      console.log(`brains-bench: round ${rep + 1}/${reps} ${s} ${b}`);
      const r = spawnSync(process.execPath, [TAKE, s, b, "--out", out], { stdio: ["ignore", "ignore", "inherit"], env: { ...process.env, COMPARE_SET: "brains" } });
      if (r.status) console.log(`brains-bench: take exited ${r.status}; its row says why`);
    }
  }
  console.log(`brains-bench: done; summarize with --summary --since ${since}`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  if (args.includes("--summary")) {
    const s = summarize(readRows(out), { since: flag("--since"), scenarios: flag("--scenarios") && list("--scenarios") });
    const file = join(out, "brains-summary.json");
    writeFileSync(file, JSON.stringify(s, null, 2) + "\n");
    for (const r of s.results) console.log(`${r.scenario} ${r.brain}: ${r.passes}/${r.runs}, median ${r.median_ms} ms (${r.min_ms}-${r.max_ms})`);
    console.log(file);
  } else runTakes();
}
