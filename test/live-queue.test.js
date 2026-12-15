import { test } from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { HELD_ENV, enterLiveQueue, listQueue, queueCommand, startOf } from "../src/live-queue.js";

const scratch = () => mkdtempSync(join(tmpdir(), "osd-queue-"));
const quiet = { pollMs: 30, log() {} };
const MODULE = new URL("../src/live-queue.js", import.meta.url).href;

// A separate process that holds the queue for `holdMs` and records when it ran.
function holder(dir, out, label, holdMs) {
  const code = `import { enterLiveQueue } from ${JSON.stringify(MODULE)};
    import { appendFileSync } from "node:fs";
    const release = await enterLiveQueue(${JSON.stringify(label)}, { dir: ${JSON.stringify(dir)}, pollMs: 30, log() {} });
    appendFileSync(${JSON.stringify(out)}, "start ${label} " + Date.now() + "\\n");
    await new Promise((ok) => setTimeout(ok, ${holdMs}));
    appendFileSync(${JSON.stringify(out)}, "end ${label} " + Date.now() + "\\n");
    release();`;
  const env = { ...process.env };
  delete env[HELD_ENV];
  const p = spawn(process.execPath, ["--input-type=module", "-e", code], { stdio: "inherit", env });
  return new Promise((ok) => p.on("exit", ok));
}

test("tickets of dead or reused pids are dropped", () => {
  const dir = scratch();
  writeFileSync(join(dir, "0000000000001-999999.json"), JSON.stringify({ pid: 999999, start: "x", label: "gone" }));
  writeFileSync(join(dir, "0000000000002-1.json"), JSON.stringify({ pid: process.pid, start: "not this process", label: "reused" }));
  assert.deepEqual(listQueue(dir), []);
  assert.equal(existsSync(join(dir, "0000000000001-999999.json")), false);
});

test("holders run one at a time, in arrival order", async () => {
  const dir = scratch();
  const out = join(scratch(), "log");
  const a = holder(dir, out, "A", 400);
  await new Promise((ok) => setTimeout(ok, 150));
  const b = holder(dir, out, "B", 100);
  await Promise.all([a, b]);
  const lines = readFileSync(out, "utf8").trim().split("\n").map((l) => l.split(" "));
  assert.deepEqual(lines.map((l) => `${l[0]} ${l[1]}`), ["start A", "end A", "start B", "end B"]);
  assert.ok(Number(lines[2][2]) >= Number(lines[1][2]), "B starts only after A ends");
  assert.deepEqual(listQueue(dir), []);
});

test("a waiter whose holder dies moves up", async () => {
  const dir = scratch();
  mkdirSync(dir, { recursive: true });
  const sleeper = spawn("sleep", ["30"]);
  await new Promise((ok) => setTimeout(ok, 100));
  writeFileSync(join(dir, "0000000000001-1.json"), JSON.stringify({ pid: sleeper.pid, start: startOf(sleeper.pid), label: "crashes" }));
  assert.equal(listQueue(dir).length, 1);
  setTimeout(() => sleeper.kill("SIGKILL"), 200);
  const t0 = Date.now();
  const release = await enterLiveQueue("next", { dir, ...quiet });
  assert.ok(Date.now() - t0 >= 150, "waited for the holder");
  release();
});

test("a child of the holder passes straight through", async () => {
  const dir = scratch();
  const release = await enterLiveQueue("outer", { dir, ...quiet });
  assert.ok(process.env[HELD_ENV]);
  const inner = await enterLiveQueue("inner", { dir, ...quiet });
  assert.equal(listQueue(dir).length, 1, "no second ticket");
  inner();
  release();
  assert.equal(process.env[HELD_ENV], undefined);
  assert.deepEqual(listQueue(dir), []);
});

test("queue runs a command and returns its exit code", async () => {
  const dir = scratch();
  assert.equal(await queueCommand(["--", process.execPath, "-e", "process.exit(3)"], { dir }), 3);
  assert.deepEqual(listQueue(dir), []);
});
