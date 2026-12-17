#!/usr/bin/env node
// All Skydive takes in one hold of the live queue.
//
//   node bench/compare-video/skydive-batch.js <scenario>... [--out <dir>] [--timeout <s>] [--rehearse]
//
// Skydive's launcher takes typing when it is opened with its own shortcut, ⌃Space, which
// OpenSkydive's command bar holds on this kind of setup. For the batch only, OpenSkydive's
// command-bar shortcut moves to ⌃⌥⌘F12 (lib/osd-hotkey.js), Skydive's helper is started afresh so it
// registers ⌃Space, and each scenario runs as `take.js <scenario> skydive` with
// SKYDIVE_CTRL_SPACE=1. Whatever happens (an error, a failed take, Ctrl-C), OpenSkydive's ⌃Space is
// put back and read back from its defaults before the batch exits.
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { CHATGPT, SKYDIVE, closeSkydive, setSkydive } from "./drivers/common.js";
import { activate, frontApp, isRunning, quit } from "./lib/mac.js";
import { freeCtrlSpace, restoreCtrlSpace, storedHotkey } from "./lib/osd-hotkey.js";
import { loadScenario } from "./lib/scenarios.js";
import { sleep } from "./lib/sh.js";

const args = process.argv.slice(2);
const ids = args.filter((a, i) => !a.startsWith("--") && !["--out", "--timeout"].includes(args[i - 1]));
const passOn = args.filter((a) => !ids.includes(a));
const self = fileURLToPath(import.meta.url);
const take = new URL("./take.js", import.meta.url).pathname;

const run = (cmd, argv, env = {}) => new Promise((ok) => {
  const child = spawn(cmd, argv, { stdio: "inherit", env: { ...process.env, ...env } });
  child.on("exit", (code) => ok(code ?? 1));
});

// Restarts Skydive's helper (ChatGPT starts it when its Skydive button is pressed), so it
// registers ⌃Space now that the shortcut is free, and leaves its launcher closed.
async function restartSkydive() {
  if (await isRunning(SKYDIVE)) await quit(SKYDIVE, 10000);
  const front = await frontApp();
  await setSkydive(true);
  await sleep(1500);
  await closeSkydive();
  if (front && front !== CHATGPT) await activate(front);
}

let restoring = null;
const restore = () => (restoring ??= restoreCtrlSpace()
  .then((h) => console.log(`skydive-batch: OpenSkydive command-bar shortcut restored: ${JSON.stringify(h)}`))
  .catch((e) => { console.error(`skydive-batch: RESTORE FAILED, put ⌃Space back in OpenSkydive Settings > Shortcuts: ${e.message}`); process.exitCode = 3; }));

async function main() {
  if (!ids.length) { console.error("usage: skydive-batch.js <scenario>... [--out <dir>] [--timeout <s>] [--rehearse]"); return 2; }
  const scenarios = await Promise.all(ids.map(loadScenario));
  if (!process.env.OPENSKYDIVE_QUEUE_HELD) {
    const apps = [...new Set(scenarios.flatMap((s) => s.apps))];
    return run("openskydive", ["queue", ...apps.flatMap((a) => ["--app", a]), "--", process.execPath, self, ...args], { FOCUS_STEAL_OK: "1" });
  }
  for (const sig of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(sig, async () => { await restore(); process.exit(130); });
  const results = [];
  try {
    const moved = await freeCtrlSpace();
    console.log(`skydive-batch: OpenSkydive command-bar shortcut ${moved ? "moved off" : "was already off"} ⌃Space: ${JSON.stringify(await storedHotkey())}`);
    await restartSkydive();
    for (const s of scenarios) {
      const code = await run(process.execPath, [take, s.id, "skydive", ...passOn], { SKYDIVE_CTRL_SPACE: "1" });
      results.push({ scenario: s.id, exit: code });
    }
  } finally {
    await restore();
  }
  console.log(JSON.stringify({ batch: results }, null, 1));
  return results.every((r) => r.exit === 0) ? process.exitCode ?? 0 : 1;
}

main().then((c) => process.exit(c), async (e) => { console.error(e.stack || e.message); await restore(); process.exit(1); });
