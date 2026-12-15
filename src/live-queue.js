// Host-wide FIFO queue for live tests: everything that drives real apps, the real mouse, the
// approvals list or the service on 18790 (test/e2e-*.js, bench/*, `openskydive restart`). Several
// agent tabs work in this checkout at once; without the queue their runs type into the same
// Calculator, move the same pointer and restart the service under each other. Unit tests
// (`npm test`) use fakes, temp dirs and port 0, so they never queue.
//
// One holder at a time, first come first served. A ticket is a file named <ms>-<pid>.json; a
// ticket whose process died (or whose pid was reused) is dropped, so a crash never blocks the
// queue. A child of the holder inherits OPENSKYDIVE_QUEUE_HELD and passes straight through, so a
// queued script may call `openskydive restart` or another queued script without deadlock.
import { execFileSync } from "node:child_process";
import { mkdirSync, readdirSync, readFileSync, renameSync, unlinkSync, writeFileSync } from "node:fs";
import { constants, homedir } from "node:os";
import { join } from "node:path";

export const QUEUE_DIR = process.env.OPENSKYDIVE_QUEUE_DIR || join(homedir(), ".local/state/openskydive/live-queue");
export const HELD_ENV = "OPENSKYDIVE_QUEUE_HELD";
const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));

// The process start time guards against pid reuse: a ticket is live only while the same process runs.
export function startOf(pid) {
  try { return execFileSync("ps", ["-o", "lstart=", "-p", String(pid)]).toString().trim() || null; } catch { return null; }
}

function alive(t) {
  try { process.kill(t.pid, 0); } catch (e) { if (e.code !== "EPERM") return false; }
  return startOf(t.pid) === t.start;
}

// Live tickets in queue order; dead ones are removed on the way.
export function listQueue(dir = QUEUE_DIR) {
  let names;
  try { names = readdirSync(dir).filter((n) => n.endsWith(".json")).sort(); } catch { return []; }
  const out = [];
  for (const name of names) {
    let t;
    try { t = JSON.parse(readFileSync(join(dir, name), "utf8")); } catch { continue; }
    if (alive(t)) out.push({ ...t, name });
    else try { unlinkSync(join(dir, name)); } catch { /* another waiter removed it */ }
  }
  return out;
}

const heldByAncestor = (dir) => {
  const held = process.env[HELD_ENV];
  return !!held && listQueue(dir).some((t) => t.name === held);
};

// Waits until this process is at the head of the queue; resolves a release function. Releases on
// exit, and unless `signals` is false on SIGINT/SIGTERM/SIGHUP (then re-raises the signal).
export async function enterLiveQueue(label, { dir = QUEUE_DIR, pollMs = 500, log = (m) => console.error(m), signals = true } = {}) {
  if (heldByAncestor(dir)) return () => {};
  mkdirSync(dir, { recursive: true });
  const name = `${String(Date.now()).padStart(13, "0")}-${process.pid}.json`;
  const path = join(dir, name);
  const ticket = { pid: process.pid, start: startOf(process.pid), label, cwd: process.cwd(), at: new Date().toISOString() };
  writeFileSync(`${path}.tmp`, JSON.stringify(ticket));
  renameSync(`${path}.tmp`, path);
  let released = false;
  const release = () => {
    if (released) return;
    released = true;
    try { unlinkSync(path); } catch { /* already gone */ }
    if (process.env[HELD_ENV] === name) delete process.env[HELD_ENV];
    process.off("exit", release);
    for (const sig of SIGNALS) process.off(sig, onSignal);
  };
  const onSignal = (sig) => { release(); process.kill(process.pid, sig); };
  process.on("exit", release);
  if (signals) for (const sig of SIGNALS) process.once(sig, onSignal);
  const t0 = Date.now();
  let shown = null;
  for (;;) {
    const q = listQueue(dir);
    const i = q.findIndex((t) => t.name === name);
    if (i === 0) break;
    if (i < 0) { release(); throw new Error(`live queue ticket ${path} vanished`); }
    if (shown !== q[0].name) {
      shown = q[0].name;
      log(`openskydive queue: waiting behind "${q[0].label}" (pid ${q[0].pid}, since ${q[0].at}); position ${i + 1} of ${q.length}`);
    }
    await sleep(pollMs);
  }
  if (shown) log(`openskydive queue: running "${label}" after ${Math.round((Date.now() - t0) / 1000)} s`);
  process.env[HELD_ENV] = name;
  return release;
}

const SIGNALS = ["SIGINT", "SIGTERM", "SIGHUP"];

// `openskydive queue`: with no command, print the queue; with one, run it holding the queue (for a
// sequence the scripts do not queue themselves, such as `openskydive queue -- sh -c "a && b"`).
export async function queueCommand(args, { dir = QUEUE_DIR } = {}) {
  const cmd = args[0] === "--" ? args.slice(1) : args;
  if (!cmd.length) {
    const q = listQueue(dir);
    if (!q.length) console.log("live queue: empty");
    q.forEach((t, i) => console.log(`${i === 0 ? "running" : `waiting ${i}`}  pid ${t.pid}  since ${t.at}  ${t.label}  (${t.cwd})`));
    return 0;
  }
  const { spawn } = await import("node:child_process");
  // The wrapper outlives its child: signals go to the child, and the ticket goes when the child exits.
  const release = await enterLiveQueue(cmd.join(" "), { dir, signals: false });
  const child = spawn(cmd[0], cmd.slice(1), { stdio: "inherit" });
  const forward = (sig) => child.kill(sig);
  for (const sig of SIGNALS) process.on(sig, forward);
  const code = await new Promise((ok) => {
    child.on("error", (e) => { console.error(`openskydive queue: ${e.message}`); ok(127); });
    child.on("exit", (c, sig) => ok(c ?? 128 + (constants.signals[sig] ?? 0)));
  });
  release();
  return code;
}
