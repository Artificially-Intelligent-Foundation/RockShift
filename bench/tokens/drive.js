#!/usr/bin/env node
// Every agent × tool × task × rep of the token comparison, one queued run each (so other live tests
// interleave), tools alternating within a rep so host load drifts hit both sides alike.
//   node bench/tokens/drive.js [--agent claude,codex,antigravity] [--task calculator,textedit,settings] [--reps 3] [--out file]
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { TASKS } from "./tasks.js";

const arg = (n, d) => { const i = process.argv.indexOf(`--${n}`); return i > 0 ? process.argv[i + 1] : d; };
const agents = arg("agent", "claude,codex,antigravity").split(",");
const tasks = TASKS.filter((t) => arg("task", TASKS.map((x) => x.name).join(",")).split(",").includes(t.name));
const reps = Number(arg("reps", 3));
const out = arg("out", fileURLToPath(new URL("./results/runs.jsonl", import.meta.url)));
const once = fileURLToPath(new URL("./once.js", import.meta.url));

for (let rep = 1; rep <= reps; rep++) {
  for (const agent of agents) for (const task of tasks) {
    const tools = rep % 2 ? ["osd", "sky"] : ["sky", "osd"];
    for (const tool of tools) {
      const r = spawnSync("openskydive", ["queue", "--app", task.app, "--", process.execPath, once, "--agent", agent, "--tool", tool, "--task", task.name, "--rep", String(rep), "--out", out], { encoding: "utf8" });
      process.stdout.write((r.stdout || "").split("\n").filter((l) => l.startsWith("{")).join("\n") + "\n");
      if (r.status) process.stderr.write(r.stderr.slice(-500));
    }
  }
}
