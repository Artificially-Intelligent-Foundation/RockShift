// `openskydive restart`: restart the service on the port, whoever hosts it. OpenSkydive.app hosts it
// (under the app's Accessibility and Screen Recording grants) and starts it again when its node
// process exits cleanly, so a SIGTERM to the listener is a restart. Waits until /health answers
// from a new process.
import { execFileSync } from "node:child_process";

const health = (port) => fetch(`http://127.0.0.1:${port}/health`, { signal: AbortSignal.timeout(1500) }).then((r) => r.json()).catch(() => null);
const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));

export function listener(port) {
  try {
    return Number(execFileSync("lsof", ["-nP", "-t", `-iTCP:${port}`, "-sTCP:LISTEN"]).toString().trim().split("\n")[0]) || null;
  } catch { return null; }
}

export async function restart(port = 18790, { waitMs = 30000 } = {}) {
  const pid = listener(port);
  if (!pid) {
    console.error(`openskydive restart: nothing listens on ${port}; open OpenSkydive.app to start the service`);
    return 1;
  }
  const before = (await health(port))?.started;
  process.kill(pid, "SIGTERM");
  const t0 = Date.now();
  while (Date.now() - t0 < waitMs) {
    await sleep(250);
    const h = await health(port);
    if (h?.started && h.started !== before) {
      console.log(`openskydive restart: pid ${listener(port)} serves ${port} (started ${h.started}, ax_trusted ${h.ax_trusted}) after ${Date.now() - t0} ms`);
      return 0;
    }
  }
  console.error(`openskydive restart: sent SIGTERM to pid ${pid}, but no new service answered on ${port} within ${waitMs / 1000} s; is OpenSkydive.app running?`);
  return 1;
}
