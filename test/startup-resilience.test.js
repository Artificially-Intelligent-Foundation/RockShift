// The service must start on any Mac (issue #27): an unwritable or blocked state folder, a typo in the
// config's executor backend or a port held by another program never leaves the app without a service.
import { test } from "node:test";
import assert from "node:assert/strict";
import { chmodSync, mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { createServer } from "node:net";
import { spawn } from "node:child_process";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { firstUsableDir, cachedDir } from "../src/platform/statedir.js";
import { executorConfig } from "../src/config.js";
import { PORT_IN_USE } from "../src/http.js";

const root = () => mkdtempSync(join(tmpdir(), "osd-state-"));
const asRoot = process.getuid?.() === 0; // root writes anywhere, so the read-only cases do not apply

test("firstUsableDir takes the first candidate that can be created and written", () => {
  const r = root();
  assert.equal(firstUsableDir([join(r, "a/b"), join(r, "c")]), join(r, "a/b"));
});

test("firstUsableDir skips a candidate that is a file", () => {
  const r = root();
  writeFileSync(join(r, "openskydive"), "x");
  assert.equal(firstUsableDir([join(r, "openskydive"), join(r, "fallback")]), join(r, "fallback"));
});

test("firstUsableDir skips a candidate under a read-only folder", { skip: asRoot || process.platform === "win32" }, () => {
  const r = root();
  mkdirSync(join(r, "local"));
  chmodSync(join(r, "local"), 0o555);
  try {
    assert.equal(firstUsableDir([join(r, "local/state/openskydive"), join(r, "support")]), join(r, "support"));
  } finally { chmodSync(join(r, "local"), 0o755); }
});

test("firstUsableDir keeps the usual path when nothing is usable", () => {
  const fail = () => { throw new Error("EACCES"); };
  assert.equal(firstUsableDir(["/x/one", "/x/two"], { mkdir: fail }), "/x/one");
});

test("cachedDir resolves once per process", () => {
  let calls = 0;
  const get = cachedDir(() => { calls++; return [join(root(), "s")]; });
  assert.equal(get(), get());
  assert.equal(calls, 1);
});

test("an unknown executor backend in the file falls back to native", () => {
  assert.equal(executorConfig({}, { executor: { backend: "codex" } }).backend, "native");
});

test("the service exits with PORT_IN_USE when another program holds its port", async () => {
  const blocker = createServer((s) => s.end());
  await new Promise((ok) => blocker.listen(0, "127.0.0.1", ok));
  const port = blocker.address().port;
  const home = root();
  try {
    const child = spawn(process.execPath, ["bin/openskydive.js", "serve", "--port", String(port)], {
      env: { ...process.env, HOME: home, OPENSKYDIVE_CONFIG: join(home, "none.json"), OPENSKYDIVE_LOG_DIR: home, OPENSKYDIVE_TRACES_DIR: join(home, "t") },
      stdio: "ignore",
    });
    const code = await new Promise((ok) => {
      const t = setTimeout(() => { child.kill("SIGKILL"); ok("timeout"); }, 20000);
      child.on("exit", (c) => { clearTimeout(t); ok(c); });
    });
    assert.equal(code, PORT_IN_USE);
  } finally { blocker.close(); }
});
