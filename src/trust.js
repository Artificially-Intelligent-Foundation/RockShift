// `openskydive trust`: list, allow or revoke the apps the executor may control. The executor already
// approves an app a task names (src/executor/approvals.js); this is the manual form, for setup
// scripts and tests that clean up after themselves.
import { execFileSync } from "node:child_process";
import { approve, revoke, listApproved } from "./executor/approvals.js";

// A bundle id as given, or the id inside an .app path.
export function bundleIdOf(arg) {
  const a = arg.replace(/\/+$/, "");
  if (a.endsWith(".app") || a.includes("/")) {
    return execFileSync("/usr/bin/defaults", ["read", `${a}/Contents/Info`, "CFBundleIdentifier"]).toString().trim();
  }
  if (!/^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+$/.test(a)) throw new Error(`"${arg}" is neither a bundle id nor an .app path`);
  return a;
}

export function trust([action, app], { path, log = console.log } = {}) {
  try {
    if (action === "list" && !app) { for (const id of listApproved(path)) log(id); return 0; }
    if (!app || !["allow", "revoke"].includes(action)) throw new Error("usage: openskydive trust allow|revoke <bundle id | App.app> | list");
    const id = bundleIdOf(app);
    if (action === "allow") {
      if (!approve(id, path)) throw new Error(`${id} is high risk (a browser, password manager or terminal); OpenSkydive does not control it`);
      log(`allowed: ${id}`);
    } else {
      log(revoke(id, path) ? `revoked: ${id}` : `${id} was not allowed`);
    }
    return 0;
  } catch (e) {
    console.error(`openskydive trust: ${e.message}`);
    return 2;
  }
}
