// The signed-in account on this machine (docs/account.md): one JSON file, mode 0600 (on Windows an
// ACL that grants the signed-in user alone, without inherited entries), holding the
// OpenSkydive device token, the last `account` answer and the user's cloud choices. Nothing here is
// ever written to the shared config file, so a config shared or pasted elsewhere carries no token.
import { readFileSync, writeFileSync, rmSync, mkdirSync, chmodSync, existsSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { dirname } from "node:path";

let sid = null;
// The current user's SID, from `whoami /user` ("domain\\user","S-1-5-21-…").
function userSid(run) {
  sid ??= /"(S-1-[\d-]+)"/.exec(run("whoami", ["/user", "/fo", "csv", "/nh"], { windowsHide: true, timeout: 10000 }).toString())?.[1] ?? null;
  return sid;
}

// Windows ignores the mode bits: drop the inherited entries (SYSTEM, Administrators) and grant the
// user alone. A failure leaves the file in the user's own profile, readable by that user and admins.
export function restrictToUser(file, { os = process.platform, run = execFileSync } = {}) {
  if (os !== "win32") return false;
  try {
    const s = userSid(run);
    if (!s) return false;
    run("icacls", [file, "/inheritance:r", "/grant:r", `*${s}:F`], { windowsHide: true, timeout: 10000, stdio: "ignore" });
    return true;
  } catch { return false; }
}

export class AccountStore {
  constructor(file) { this.file = file; }

  // {token, account, memory_sync, memory_sent} or {} when signed out or unreadable.
  load() {
    try { return existsSync(this.file) ? JSON.parse(readFileSync(this.file, "utf8")) : {}; } catch { return {}; }
  }

  save(v) {
    mkdirSync(dirname(this.file), { recursive: true });
    writeFileSync(this.file, JSON.stringify(v, null, 1), { mode: 0o600 });
    try { chmodSync(this.file, 0o600); } catch { /* Windows: restrictToUser */ }
    restrictToUser(this.file);
  }

  update(patch) {
    const next = { ...this.load(), ...patch };
    this.save(next);
    return next;
  }

  clear() { rmSync(this.file, { force: true }); }
}
