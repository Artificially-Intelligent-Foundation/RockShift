// Real Electron app A/B of `public` vs `skylight` routes (Obsidian, Discord).
//
//   openskydive queue -- node bench/skylight/apps.js [reps]
//
// Starts native/build/OpenSkydiveNative.app on its own socket so the running service stays
// untouched. Judges every op by independent readback (file on disk or AX value), while sampling
// front app, pointer position and user AX focus around each op.
import { execFile } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { NativeClient } from "../../src/executor/native/client.js";
import { enterLiveQueue } from "../../src/live-queue.js";
import { frontWatch } from "../compare/probes.js";

const here = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(here, "../..");
const reps = Number(process.argv.find((a) => /^\d+$/.test(a)) ?? 3);
const TMP = join(process.env.TMPDIR || tmpdir(), "openskydive-skylight-apps");
const HELPER = join(ROOT, "native/build/OpenSkydiveNative.app");
const SOCK = join(TMP, "native.sock");
const PROBE = join(TMP, "focusprobe");
const sh = (c, a) => new Promise((ok) => execFile(c, a, (e, o) => ok(e ? "" : o)));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
if (!existsSync(HELPER)) throw new Error("build native/build.sh first");

mkdirSync(TMP, { recursive: true });
await sh("swiftc", ["-O", join(here, "focusprobe.swift"), "-o", PROBE]);
const probe = async () => JSON.parse((await sh(PROBE, [])) || "{}");
const leave = await enterLiveQueue("bench/skylight/apps");

rmSync(SOCK, { force: true });
await sh("/usr/bin/open", [
  "-g", "-j", "-n", "-a", HELPER,
  "--env", `OPENSKYDIVE_NATIVE_SOCK=${SOCK}`,
  "--env", `OPENSKYDIVE_NATIVE_LOCK=${join(TMP, "native.lock")}`,
]);
for (let i = 0; i < 100 && !existsSync(SOCK); i++) await sleep(100);
await sleep(500);

const client = new NativeClient({ path: SOCK });
const op = (name, args = {}) => client.call(name, args, { launch: false }).then(
  (r) => ({ ok: true, ...r }),
  (e) => ({ ok: false, error: e.message }),
);
const rows = [];

async function measure(name, targetApp, route, run, check) {
  const before = await probe(), stop = frontWatch(50), t0 = Date.now();
  const r = await run();
  const ms = Date.now() - t0;
  await sleep(400);
  const fronts = await stop(), after = await probe();
  const pass = !!r.ok && (await check(r));
  const row = {
    name, route, pass, ms, error: r.error, focusTaken: !!r.focusTaken,
    routeUsed: r.route ?? null, verified: r.verified ?? null,
    frontsDuring: fronts.map((f) => f.app),
    frontToTarget: fronts.some((f) => f.app === targetApp),
    pointerMoved: String(before.pointer) !== String(after.pointer),
    userFocusChanged: before.focusedWindow !== after.focusedWindow || before.focusedRole !== after.focusedRole,
  };
  rows.push(row);
  console.log(JSON.stringify(row));
  return row;
}

async function restoreFront(prev) {
  if (prev && (await probe()).front !== prev) {
    await sh("/usr/bin/open", ["-b", prev]);
    await sleep(600);
  }
}

function findAllAxIndices(axText, pattern) {
  const out = [];
  for (const line of (axText || "").split("\n")) {
    const m = /^\t*(\d+)\s+(.*)$/.exec(line);
    if (m && pattern.test(m[2])) out.push({ index: Number(m[1]), desc: m[2] });
  }
  return out;
}

function findAxIndex(axText, pattern) {
  return findAllAxIndices(axText, pattern)[0]?.index ?? null;
}

async function testObsidian() {
  const APP = "md.obsidian";
  const vault = join(homedir(), "Documents/Obsidian Vault");
  if (!existsSync("/Applications/Obsidian.app") || !existsSync(vault)) {
    console.log(JSON.stringify({ app: "obsidian", skip: "not installed or no vault" }));
    return;
  }
  const running = (await sh("/usr/bin/pgrep", ["-f", "Obsidian.app/Contents/MacOS/Obsidian"])).trim();
  if (running) {
    console.log(JSON.stringify({ app: "obsidian", skip: "Obsidian already running" }));
    return;
  }
  const notePath = join(vault, "osd-skylight-probe.md");
  writeFileSync(notePath, "init\n");
  const prev = (await probe()).front;
  await sh("/usr/bin/open", ["-g", "obsidian://open?vault=Obsidian%20Vault&file=osd-skylight-probe"]);
  await sleep(5000);
  await restoreFront(prev);

  const ax0 = (await op("ax", { app: APP })).text || "";
  // Obsidian has two `text entry area` elements: the inline title and the CodeMirror body.
  const areas = findAllAxIndices(ax0, /^text entry area\b/i);
  const editorIdx = areas.length >= 2 ? areas.at(-1).index : (areas[0]?.index ?? null);
  const win = await op("window", { app: APP });
  const frame = await op("frame", { app: APP, max_width: 800 });
  const el = editorIdx !== null ? await op("element", { app: APP, index: editorIdx }) : { ok: false };
  const sx = frame.ok && win.ok ? frame.width / win.width : 1;
  const sy = frame.ok && win.ok ? frame.height / win.height : 1;
  const clickPt = el.ok && win.ok
    ? [Math.round((el.x - win.x) * sx), Math.round((el.y - win.y) * sy)]
    : [Math.round(frame.width * 0.55), Math.round(frame.height * 0.6)];
  console.log(JSON.stringify({ app: "obsidian", areas: areas.length, editorIdx, clickPt, axLines: ax0.split("\n").length }));

  for (let i = 0; i < reps; i++) {
    for (const route of ["public", "skylight"]) {
      writeFileSync(notePath, "");
      await sleep(900);
      await measure("obsidian-click", APP, route, () => op("click", { app: APP, target: clickPt, route }), () => true);

      const text = `OSD ${route} ${i} 中文 🚀\nline two ✅`;
      await measure("obsidian-type", APP, route, () => op("type", { app: APP, text, route }), async () => {
        for (let k = 0; k < 25; k++) {
          if (existsSync(notePath)) {
            const disk = readFileSync(notePath, "utf8");
            if (disk.includes(`OSD ${route} ${i} 中文 🚀`) && disk.includes("line two ✅")) return true;
          }
          await sleep(150);
        }
        const axNow = (await op("ax", { app: APP })).text || "";
        return axNow.includes(`OSD ${route} ${i} 中文 🚀`) && axNow.includes("line two ✅");
      });

      await measure("obsidian-key-clear", APP, route, async () => {
        const a = await op("key", { app: APP, key: "super+a", route });
        const b = await op("key", { app: APP, key: "Backspace", route });
        return { ok: a.ok && b.ok, error: a.error || b.error, focusTaken: a.focusTaken || b.focusTaken, route: a.route || b.route };
      }, async () => {
        for (let k = 0; k < 20; k++) {
          if (existsSync(notePath) && readFileSync(notePath, "utf8").trim() === "") return true;
          await sleep(150);
        }
        return false;
      });
    }
  }
  await op("reset", { app: APP });
  await op("quit", { app: APP, timeout_ms: 5000 });
  await sleep(1000);
  rmSync(notePath, { force: true });
}

async function testDiscord() {
  const APP = "com.hnc.Discord";
  if (!existsSync("/Applications/Discord.app")) {
    console.log(JSON.stringify({ app: "discord", skip: "not installed" }));
    return;
  }
  const running = (await sh("/usr/bin/pgrep", ["-f", "Discord.app/Contents/MacOS/Discord"])).trim();
  if (running) {
    console.log(JSON.stringify({ app: "discord", skip: "Discord already running" }));
    return;
  }
  const prev = (await probe()).front;
  await sh("/usr/bin/open", ["-g", "-a", "Discord"]);
  let ax0 = "";
  let fieldIdx = null;
  for (let w = 0; w < 18; w++) {
    await sleep(2000);
    await restoreFront(prev);
    ax0 = (await op("ax", { app: APP })).text || "";
    if (!ax0 || ax0.includes("Discord Updater")) continue;
    // Dismiss any promo modal dialog (e.g. Nitro) and open Quick Switcher (safe local search field).
    const closeIdx = findAxIndex(ax0, /^button\b.*Description:\s*(关闭|Close)\b/i);
    if (closeIdx !== null) {
      await op("click", { app: APP, target: closeIdx, route: "skylight" });
      await sleep(800);
      ax0 = (await op("ax", { app: APP })).text || "";
    }
    fieldIdx = findAxIndex(ax0, /^(text field|search text field|text area|text entry area|combo box)\b/i);
    if (fieldIdx === null) {
      await op("key", { app: APP, key: "super+k", route: "skylight" });
      await sleep(800);
      ax0 = (await op("ax", { app: APP })).text || "";
      fieldIdx = findAxIndex(ax0, /^(text field|search text field|text area|text entry area|combo box)\b/i);
    }
    if (fieldIdx !== null) break;
  }
  console.log(JSON.stringify({ app: "discord", fieldIdx, axLines: ax0.split("\n").length }));
  if (fieldIdx === null) {
    console.log(JSON.stringify({ app: "discord", skip: "no editable field in AX tree", sample: ax0.split("\n").slice(0, 20) }));
    await op("reset", { app: APP });
    await op("quit", { app: APP, timeout_ms: 5000 });
    return;
  }
  const win = await op("window", { app: APP });
  const el = await op("element", { app: APP, index: fieldIdx });
  const frame = await op("frame", { app: APP, max_width: 800 });
  const sx = frame.width / win.width, sy = frame.height / win.height;
  const clickPt = el.ok && win.ok ? [Math.round((el.x - win.x) * sx), Math.round((el.y - win.y) * sy)] : null;

  for (let i = 0; i < reps; i++) {
    for (const route of ["public", "skylight"]) {
      // Clear first
      await op("click", { app: APP, target: clickPt ?? fieldIdx, route: "skylight" });
      await op("key", { app: APP, key: "super+a", route: "skylight" });
      await op("key", { app: APP, key: "Backspace", route: "skylight" });
      await sleep(200);

      await measure("discord-click", APP, route, () => op("click", { app: APP, target: clickPt ?? fieldIdx, route }), () => true);

      const text = `osd_${route}_${i}_中文🚀`;
      await measure("discord-type", APP, route, () => op("type", { app: APP, text, route }), async () => {
        const axNow = (await op("ax", { app: APP })).text || "";
        return axNow.includes(text);
      });

      await measure("discord-key-clear", APP, route, async () => {
        const a = await op("key", { app: APP, key: "super+a", route });
        const b = await op("key", { app: APP, key: "Backspace", route });
        return { ok: a.ok && b.ok, error: a.error || b.error, focusTaken: a.focusTaken || b.focusTaken, route: a.route || b.route };
      }, async () => {
        const axNow = (await op("ax", { app: APP })).text || "";
        return !axNow.includes(text);
      });
    }
  }
  await op("reset", { app: APP });
  await op("quit", { app: APP, timeout_ms: 5000 });
}

try {
  await testObsidian();
  await testDiscord();
} finally {
  client.close();
  for (const p of (await sh("/usr/bin/pgrep", ["-f", `${HELPER}/Contents/MacOS/OSDNative`])).split("\n").filter(Boolean)) {
    try { process.kill(Number(p)); } catch { /* gone */ }
  }
  writeFileSync(join(here, "apps-results.json"), `${JSON.stringify({ at: new Date().toISOString(), reps, rows }, null, 1)}\n`);
  await leave();
}
