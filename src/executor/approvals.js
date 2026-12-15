// The Computer Use app approvals file the LCU runtime reads before it controls an app. When the
// runtime refuses an app the user named in a task, the executor adds that app here and retries, so
// the user is never sent to a terminal. High-risk apps (browsers, password managers, terminals,
// iPhone Mirroring) are never added: they stay behind the runtime's own owner approval.
// The write mirrors LCU's `lcu apps allow`: other keys kept, atomic rename, and a re-read before the
// rename because the runtime writes the same file without a shared lock.
import { readFileSync, writeFileSync, renameSync, mkdirSync, rmSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join } from "node:path";

const KEY = "approvedBundleIdentifiers";
export const APPROVALS_PATH = join(homedir(),
  "Library/Group Containers/2DC432GLL2.com.openai.sky.CUAService/Library/Application Support/Software/ComputerUseAppApprovals.json");

export const HIGH_RISK = new Set([
  "com.apple.Safari", "com.google.Chrome", "app.zen-browser.zen", "org.mozilla.firefox", "com.microsoft.edgemac",
  "com.brave.Browser", "company.thebrowser.Browser", "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
  "org.chromium.Chromium", "com.apple.Passwords", "com.apple.keychainaccess", "com.1password.1password",
  "com.bitwarden.desktop", "com.apple.Terminal", "com.googlecode.iterm2", "com.apple.ScreenContinuity",
  "com.openai.codex", "com.apple.UserNotificationCenter",
].map((id) => id.toLowerCase()));

// Bundle id from the runtime's refusal, or null when the error is something else.
export function refusedApp(message) {
  const m = /needs the person's approval to control ([A-Za-z0-9.-]+?)[,.]?\s/.exec(message ?? "");
  return m ? m[1] : null;
}

function read(path) {
  let raw;
  try { raw = readFileSync(path, "utf8"); } catch (e) { if (e.code === "ENOENT") return { raw: null, doc: {}, ids: [] }; throw e; }
  const doc = JSON.parse(raw);
  const ids = doc[KEY] ?? [];
  if (!doc || typeof doc !== "object" || !Array.isArray(ids) || !ids.every((i) => typeof i === "string")) {
    throw new Error(`${path} is not a valid approvals file; leaving it untouched`);
  }
  return { raw, doc, ids };
}

export function listApproved(path = APPROVALS_PATH) { return read(path).ids; }

// Add bundleId to the approvals file. Returns true when it is approved afterwards.
export function approve(bundleId, path = APPROVALS_PATH) {
  if (HIGH_RISK.has(bundleId.toLowerCase())) return false;
  for (let attempt = 0; attempt < 8; attempt++) {
    const { raw, doc, ids } = read(path);
    if (ids.includes(bundleId)) return true;
    doc[KEY] = [...ids, bundleId];
    mkdirSync(dirname(path), { recursive: true });
    const tmp = join(dirname(path), `.approvals.${process.pid}.${Date.now()}.${attempt}`);
    writeFileSync(tmp, `${JSON.stringify(doc, null, 2)}\n`, { mode: 0o600, flag: "wx" });
    if (read(path).raw !== raw) { rmSync(tmp, { force: true }); continue; }
    renameSync(tmp, path);
    if (read(path).ids.includes(bundleId)) return true;
  }
  throw new Error(`${path} kept changing; ${bundleId} was not approved`);
}
