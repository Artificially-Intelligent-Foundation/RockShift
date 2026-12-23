#!/usr/bin/env node
// Finds the steps where Freefall would have asked a person to confirm, from its own safety verdicts.
//
//   node bench/compare-video/freefall-verdicts.js <capture.pcap> --out <results dir> [--dry-run]
//
// With `confirmations = false` (founder decision C, 2026-12-19) Freefall runs on where it would
// ask, and its brain tells the client each verdict with the reason suffixed "(confirmations off)".
// Freefall keeps no record of those reasons (its session log stores only "allow" and the risk), so
// the harness captures the brain -> client WebSocket on the loopback interface while the takes run
// (tcpdump -i lo0 'tcp src port 8765'; the capture must start before Freefall connects, because
// permessage-deflate keeps one compression context per connection). This script decodes it and
// writes, into each Freefall row whose task it finds, would_confirm: [{at_s, what, reason}] in
// seconds after the task started (the instruction's Return), for compose.js to mark.
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { messages } from "./lib/wscap.js";

const args = process.argv.slice(2);
const flag = (n) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : undefined; };
const pcap = args[0], out = flag("--out");
if (!pcap || !out) { console.error("usage: freefall-verdicts.js <capture.pcap> --out <results dir> [--dry-run]"); process.exit(2); }

const msgs = await messages(readFileSync(pcap));
// Task starts: the first task.updated of each task id, with its title (the instruction).
const tasks = new Map();
for (const m of msgs.filter((m) => m.type === "task.updated")) {
  const id = m.data?.task_id;
  if (id !== undefined && !tasks.has(id)) tasks.set(id, { title: m.data.title, start: m.wall, end: m.wall });
  if (tasks.has(id)) tasks.get(id).end = m.wall;
}
const lines = new Map();
for (const m of msgs.filter((m) => m.type === "computer.commands")) for (const c of m.data?.cmds ?? []) lines.set(c.cmd_id, c.line);
const asked = msgs.filter((m) => m.type === "computer.safety.finished" && /\(confirmations off\)$/.test(m.data?.reason ?? ""));

const file = join(out, "results.json");
const rows = JSON.parse(readFileSync(file, "utf8"));
let changed = 0;
for (const row of rows.filter((r) => r.tool === "freefall" && !r.error && !r.discarded && r.started_at)) {
  const from = Date.parse(row.started_at) / 1000;
  const task = [...tasks.values()].find((t) => t.title === row.instruction && t.start >= from && t.start <= from + 600);
  if (!task) continue;
  const stop = task.start + row.ms / 1000;
  const seen = new Set();
  row.would_confirm = asked.filter((m) => m.wall >= task.start && m.wall <= stop && !seen.has(m.data.cmd_id) && seen.add(m.data.cmd_id))
    .map((m) => ({ at_s: +(m.wall - task.start).toFixed(2), what: (lines.get(m.data.cmd_id) ?? "").replace(/\\n/g, "↵").slice(0, 80), reason: m.data.reason.replace(/ \(confirmations off\)$/, "") }));
  row.would_confirm_source = "Freefall brain verdicts captured on the loopback WebSocket";
  changed++;
  console.log(`${row.scenario} ${row.started_at}: ${row.would_confirm.length} step(s) would ask`);
}
if (!args.includes("--dry-run") && changed) writeFileSync(file, JSON.stringify(rows, null, 1) + "\n");
