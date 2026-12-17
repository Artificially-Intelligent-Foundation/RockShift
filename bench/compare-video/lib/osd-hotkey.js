// OpenSkydive's command-bar shortcut, ⌃Space by default, is also Skydive's launcher shortcut, and
// macOS gives a Carbon hotkey to one app only. For Skydive takes it is moved to ⌃⌥⌘F12 through
// OpenSkydive Settings > Shortcuts (the change applies at once; the app is not restarted), and put
// back with that page's "Restore default shortcuts". Both steps are checked in OpenSkydive's
// defaults (launcherHotkey, a JSON KeyCombo).
import { OSD, SKYDIVE } from "../drivers/common.js";
import { activate, frontApp, isRunning, quit } from "./mac.js";
import { cliclick, run, sleep, until } from "./sh.js";

const CTRL_SPACE = { keyCode: 49, modifiers: 4096 };
const MOVED = { keyCode: 111, modifiers: 4096 | 2048 | 256 }; // ⌃⌥⌘F12
const SHORTCUTS = ["Shortcuts", "快捷键", "快捷鍵"];
// The recorder button is named by its row label (the shortcut itself is its title only on screen).
const BAR_ROW = ["Open or close the command bar", "打开或关闭命令栏", "打開或關閉命令列"];
const RESTORE = ["Restore default shortcuts", "恢复默认快捷键", "回復預設快捷鍵", "恢復預設快捷鍵"];

// The launcherHotkey OpenSkydive has stored, or null while it has never been changed (= ⌃Space).
export async function storedHotkey() {
  const xml = await run("defaults", ["export", OSD, "-"]);
  const m = /<key>launcherHotkey<\/key>\s*<data>([^<]+)<\/data>/.exec(xml);
  return m ? JSON.parse(Buffer.from(m[1].replace(/\s+/g, ""), "base64").toString("utf8")) : null;
}
const same = (a, b) => a?.keyCode === b.keyCode && a?.modifiers === b.modifiers;
export const holdsCtrlSpace = async () => { const h = await storedHotkey(); return !h || same(h, CTRL_SPACE); };

async function snapshot() {
  const j = JSON.parse(await run("agent-desktop", ["snapshot", "--app", "OpenSkydive", "-i", "--compact"], { timeout: 30000 }));
  const out = [];
  const walk = (n) => { if (n.ref_id) out.push(n); (n.children ?? []).forEach(walk); };
  walk(j.data.tree);
  return out;
}
const click = (ref) => run("agent-desktop", ["click", ref], { timeout: 30000 });

// Opens Settings on its Shortcuts page; returns the page's controls.
async function shortcutsPage() {
  await run("open", ["-g", "openskydive://settings"]);
  const side = await until(async () => (await snapshot()).find((n) => n.role === "treeitem" && SHORTCUTS.includes(n.name)), { timeout: 8000 });
  if (!side) throw new Error("OpenSkydive Settings has no Shortcuts page");
  await click(side.ref_id);
  await sleep(600);
  return snapshot();
}

async function closeSettings(nodes) {
  const close = nodes.find((n) => n.role === "button" && n.name === "Close");
  if (close) await click(close.ref_id).catch(() => null);
}

// Moves OpenSkydive's command-bar shortcut off ⌃Space. Returns true when it was on ⌃Space.
export async function freeCtrlSpace() {
  if (!(await holdsCtrlSpace())) return false;
  const front = await frontApp();
  try {
    const nodes = await shortcutsPage();
    const rec = nodes.find((n) => n.role === "button" && BAR_ROW.includes(n.name));
    if (!rec) throw new Error("no command-bar shortcut button in OpenSkydive Settings");
    await click(rec.ref_id);
    await sleep(400);
    if ((await frontApp()) !== OSD) throw new Error("OpenSkydive Settings is not in front to take the new shortcut");
    await cliclick("kd:ctrl,alt,cmd", "kp:f12", "ku:ctrl,alt,cmd");
    if (!(await until(async () => same(await storedHotkey(), MOVED), { timeout: 3000 }))) throw new Error("OpenSkydive did not store the new command-bar shortcut");
    await closeSettings(await snapshot());
  } finally { if (front) await activate(front).catch(() => null); }
  return true;
}

// Puts ⌃Space back: Skydive's helper is quit first so it releases the hotkey, then OpenSkydive's
// default shortcuts are restored and checked.
export async function restoreCtrlSpace() {
  if (await isRunning(SKYDIVE)) await quit(SKYDIVE, 10000);
  const front = await frontApp();
  try {
    const nodes = await shortcutsPage();
    const btn = nodes.find((n) => n.role === "button" && RESTORE.includes(n.name));
    if (!btn) throw new Error("no Restore default shortcuts button in OpenSkydive Settings");
    await click(btn.ref_id);
    if (!(await until(async () => same(await storedHotkey(), CTRL_SPACE), { timeout: 3000 }))) throw new Error("OpenSkydive's command-bar shortcut is not back on ⌃Space");
    await closeSettings(await snapshot());
  } finally { if (front) await activate(front).catch(() => null); }
  return storedHotkey();
}
