// calculator: a two-step sum in Calculator, for the model comparison (COMPARE_SET=brains). Not in
// SCENARIOS (the ten-task tool comparison); take.js loads it by id. Readback: Calculator's display,
// read through the service's MCP observe (accessibility), as in test/e2e-agent.js; it must show
// 5499 = 128 × 46 − 389. Setup clears the display through MCP act; reset clears it again and quits
// Calculator when the take started it.
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js";
import { clearState, fail, isRunning, loadState, pass, quitIfNew, saveState, sh } from "./lib.js";

const ID = "calculator";
const APP = "com.apple.calculator";
const WANT = "5499";
const URL_MCP = `${process.env.OPENSKYDIVE_URL || "http://127.0.0.1:18790"}/mcp`;

async function withMcp(fn) {
  const c = new Client({ name: "osd-compare-calculator", version: "0" }, { capabilities: {} });
  await c.connect(new StreamableHTTPClientTransport(new URL(URL_MCP)));
  try { return await fn(c); } finally { await c.close().catch(() => {}); }
}

const display = () => withMcp(async (c) => {
  const r = await c.callTool({ name: "observe", arguments: { app: APP } });
  return /Edit field, Value: ([^\n]*)/.exec(r.content[0].text)?.[1]?.replace(/[,\s\u200e\u00a0]/g, "") ?? null;
});

const clear = () => withMcp((c) => c.callTool({ name: "act", arguments: { app: APP, steps: [{ key: "Escape" }, { key: "Escape" }] } }, undefined, { timeout: 60000 }));

export default {
  id: ID,
  apps: [APP],
  instruction: "In Calculator, compute 128 × 46 − 389.",
  async setup() {
    const running = await isRunning(APP);
    saveState(ID, { running });
    if (!running) await sh("open", ["-g", "-b", APP]);
    await clear();
  },
  async readback() {
    const d = await display();
    return d === WANT ? pass(`display ${d}`) : fail(`display ${d ?? "unread"}`);
  },
  async reset() {
    const st = loadState(ID) ?? { running: true };
    await clear().catch(() => {});
    await quitIfNew(APP, st.running);
    clearState(ID);
  },
  async solve() {
    await withMcp((c) => c.callTool({ name: "act", arguments: { app: APP, steps: [{ key: "Escape" }, { type: "128*46-389=" }] } }, undefined, { timeout: 60000 }));
  },
};
