// Fast local readiness check before turn 1 of an AgentRun so missing permissions or an unready
// Windows/macOS helper never spend hosted model credits.
export function preflightFor(rt, hasFakePlanner) {
  if (rt?.preflight) return () => rt.preflight();
  const client = rt?.engine?.x?.client;
  if (!client || hasFakePlanner) return null;
  return async () => {
    let h;
    try { h = await client.call("health", {}, { timeoutMs: 2500 }); }
    catch (e) { return { ok: false, code: "not_ready", message: `OpenSkydive helper is not ready (${e.message}). Open Setup to check your environment.` }; }
    if (process.platform === "win32") {
      if (h?.interactive === false) return { ok: false, code: "permission", message: "OpenSkydive is running in a non-interactive session. Launch it from your signed-in Windows desktop." };
      if (h?.integrity && h.integrity !== "medium") return { ok: false, code: "permission", message: `OpenSkydive is running at ${h.integrity} integrity. Restart it without administrator elevation.` };
    }
    return { ok: true };
  };
}
