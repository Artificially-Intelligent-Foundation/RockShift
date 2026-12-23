// Check the control helper before starting a task.
import { platform } from "../platform/index.js";

const HEALTH_MS = 3000;

export class PermissionError extends Error {
  constructor(missing) {
    super(`OpenSkydive needs ${missing.map((m) => (m === "accessibility" ? "Accessibility" : "Screen Recording")).join(" and ")} before it can run a task. Open Settings > Permissions to allow it.`);
    this.status = 409;
    this.extra = { code: "permission", missing };
  }
}

// The approvals the helper lacks (["accessibility", "screen-recording"]), or null when none is missing or unknown.
export async function permissionGap(client, os = platform) {
  if (os.name !== "darwin" || typeof client?.call !== "function") return null;
  const health = () => client.call("health", {}, { timeoutMs: HEALTH_MS });
  let h;
  try { h = await health(); } catch { return null; }
  if ((h?.screenRecording === false || h?.accessibility === false) && typeof client.restartForScreenGrant === "function") {
    try {
      if (await client.restartForScreenGrant(await client.open({ launch: true }))) h = await health();
    } catch { /* keep the first answer */ }
  }
  const missing = [];
  if (h?.accessibility === false) missing.push("accessibility");
  if (h?.screenRecording === false) missing.push("screen-recording");
  return missing.length ? missing : null;
}

// Require known missing helper permissions to be granted before starting a task.
export async function assertCanRun(runs, _provider, os = platform) {
  const missing = await permissionGap(runs.rt.executor?.client, os);
  if (missing) throw new PermissionError(missing);
}
