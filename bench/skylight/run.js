// A/B of the native helper's input routes, `public` (CGEventPostToPid) and `skylight`
// (docs/native-pointer.md#skylight-route), on an Electron fixture and on Cursor's Monaco editor.
//
//   OSD_ELECTRON=/path/to/Electron.app node bench/skylight/run.js [reps] [--cursor]
//
// It starts a second helper from native/build on its own socket (the service's helper keeps
// running), the fixture in the background, and with --cursor a throwaway Cursor profile (Electron
// takes the front at launch: the run gives it back at once). Every row is judged by the target, never
// by the helper's reply: the fixture's state file (clicks, canvas hit point, text, keys) or the file
// Cursor saved. Around each op it records the front apps seen every 50 ms, the pointer and the front
// app's AX focused window and element (focusprobe.swift). Joins the live-test queue itself.
import { execFile, spawn } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { NativeClient } from "../../src/executor/native/client.js";
import { enterLiveQueue } from "../../src/live-queue.js";
import { axIndex } from "../compare/backends.js";
import { frontWatch } from "../compare/probes.js";

const here = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(here, "../..");
const ELECTRON = process.env.OSD_ELECTRON;
const reps = Number(process.argv.find((a) => /^\d+$/.test(a)) ?? 3);
const withCursor = process.argv.includes("--cursor");
const TMP = join(process.env.TMPDIR || tmpdir(), "openskydive-skylight");
const HELPER = join(ROOT, "native/build/OpenSkydiveNative.app");
const SOCK = join(TMP, "native.sock"), STATE = join(TMP, "fixture.json"), PROBE = join(TMP, "focusprobe");
const sh = (c, a) => new Promise((ok) => execFile(c, a, (e, o) => ok(e ? "" : o)));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const fx = () => (existsSync(STATE) ? JSON.parse(readFileSync(STATE, "utf8")) : null);
if (!ELECTRON || !existsSync(HELPER)) throw new Error("set OSD_ELECTRON to an Electron.app and build native/build.sh first");

mkdirSync(TMP, { recursive: true });
await sh("swiftc", ["-O", join(here, "focusprobe.swift"), "-o", PROBE]);
const probe = async () => JSON.parse((await sh(PROBE, [])) || "{}");
const leave = await enterLiveQueue("bench/skylight");
rmSync(STATE, { force: true });
const fixture = spawn(`${ELECTRON}/Contents/MacOS/Electron`, [join(here, "fixture")],
  { env: { ...process.env, FIXTURE_STATE: STATE }, stdio: "ignore", detached: true });
await sh("/usr/bin/open", ["-g", "-j", "-n", "-a", HELPER, "--env", `OPENSKYDIVE_NATIVE_SOCK=${SOCK}`,
  "--env", `OPENSKYDIVE_NATIVE_LOCK=${join(TMP, "native.lock")}`]);
for (let i = 0; i < 100 && !(existsSync(SOCK) && fx()); i++) await sleep(100);
await sleep(1500);
const client = new NativeClient({ path: SOCK });
const op = (name, args = {}) => client.call(name, args, { launch: false }).then((r) => ({ ok: true, ...r }), (e) => ({ ok: false, error: e.message }));
const rows = [];

async function measure(name, route, run, check) {
  const before = await probe(), f0 = fx(), stop = frontWatch(50), t0 = Date.now();
  const r = await run();
  const ms = Date.now() - t0;
  await sleep(400);
  const fronts = await stop(), after = await probe(), f1 = fx();
  const row = { name, route, pass: !!r.ok && check(f0, f1), ms, error: r.error, focusTaken: !!r.focusTaken,
    frontsDuring: fronts.map((f) => f.app), pointerMoved: String(before.pointer) !== String(after.pointer),
    userFocusChanged: before.focusedWindow !== after.focusedWindow || before.focusedRole !== after.focusedRole };
  rows.push(row);
  console.log(JSON.stringify(row));
}

const APP = ELECTRON;
const win = await op("window", { app: APP });
const k = (await op("frame", { app: APP, max_width: 640 })).width / win.width;
const at = (x, y) => [Math.round(x * k), Math.round((28 + y) * k)]; // page point -> frame pixels
for (let i = 0; i < reps; i++) {
  for (const route of ["public", "skylight"]) {
    await measure("fixture-click", route, () => op("click", { app: APP, target: at(146, 76), route }), (a, b) => b.clicks > a.clicks);
    await measure("fixture-canvas-point", route, () => op("click", { app: APP, target: at(360, 46), route }), (a, b) => {
      const h = b.canvas.at(-1);
      return b.canvas.length > a.canvas.length && Math.abs(h[0] - 40) < 6 && Math.abs(h[1] - 30) < 6;
    });
    const text = `osd ${route} ${i} 你好`;
    await measure("fixture-type", route, () => op("type", { app: APP, text, route }), (a, b) => b.text.endsWith(text));
    await measure("fixture-key", route, () => op("key", { app: APP, key: "Escape", route }), (a, b) => b.keys.length > a.keys.length);
  }
}
await op("reset", { app: APP });
if (withCursor) await cursorRounds();
client.close();
process.kill(-fixture.pid);
for (const p of (await sh("/usr/bin/pgrep", ["-f", `${HELPER}/Contents/MacOS/OSDNative`])).split("\n").filter(Boolean)) process.kill(Number(p));
writeFileSync(join(here, "results.json"), `${JSON.stringify({ at: new Date().toISOString(), reps, rows }, null, 1)}\n`);
await leave();

async function cursorRounds() {
  const CUR = "com.todesktop.230313mzl4w4u92";
  const prof = join(TMP, "cursor-profile"), file = join(TMP, "cursor.txt");
  const all = (await sh("/usr/bin/pgrep", ["-f", "Cursor.app/Contents/MacOS/Cursor"])).split("\n").filter(Boolean);
  if (all.length) return console.log(JSON.stringify({ name: "cursor", skip: "a Cursor is already running" }));
  writeFileSync(file, "");
  const prev = (await probe()).front;
  await sh("/usr/bin/open", ["-g", "-n", "-a", "Cursor", "--args", "--user-data-dir", prof, "--extensions-dir", `${prof}-ext`, "--new-window", file]);
  await sleep(9000);
  if (prev && (await probe()).front !== prev) await sh("/usr/bin/open", ["-b", prev]); // Electron took the front at launch
  await sleep(1500);
  for (let i = 0; i < reps; i++) for (const route of ["public", "skylight"]) {
    writeFileSync(file, "");
    await sleep(1500);
    const text = `OSD ${route} ${i} 中文 🚀\nline two ✅`;
    const idx = axIndex((await op("ax", { app: CUR })).text, /^editor\b/);
    if (idx !== null) await op("click", { app: CUR, target: idx, route });
    await measure("cursor-type-save", route, async () => {
      const t = await op("type", { app: CUR, text, route });
      const s = await op("key", { app: CUR, key: "super+s", route });
      return { ok: t.ok && s.ok, error: t.error || s.error, focusTaken: t.focusTaken || s.focusTaken };
    }, () => readFileSync(file, "utf8") === text);
  }
  await op("reset", { app: CUR });
  for (const p of (await sh("/usr/bin/pgrep", ["-f", prof])).split("\n").filter(Boolean)) process.kill(Number(p));
}
