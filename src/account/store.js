// The signed-in account on this machine (docs/account.md): one JSON file, mode 0600, holding the
// OpenSkydive device token, the last `account` answer and the user's cloud choices. Nothing here is
// ever written to the shared config file, so a config shared or pasted elsewhere carries no token.
import { readFileSync, writeFileSync, rmSync, mkdirSync, chmodSync, existsSync } from "node:fs";
import { dirname } from "node:path";

export class AccountStore {
  constructor(file) { this.file = file; }

  // {token, account, memory_sync, memory_sent} or {} when signed out or unreadable.
  load() {
    try { return existsSync(this.file) ? JSON.parse(readFileSync(this.file, "utf8")) : {}; } catch { return {}; }
  }

  save(v) {
    mkdirSync(dirname(this.file), { recursive: true });
    writeFileSync(this.file, JSON.stringify(v, null, 1), { mode: 0o600 });
    try { chmodSync(this.file, 0o600); } catch { /* Windows: the file sits in the user's own profile */ }
  }

  update(patch) {
    const next = { ...this.load(), ...patch };
    this.save(next);
    return next;
  }

  clear() { rmSync(this.file, { force: true }); }
}
