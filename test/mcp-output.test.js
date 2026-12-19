// MCP output modes (compatible vs compact), structuredContent, and outputSchema validation
// through the real MCP SDK Client + Server.
import { test } from "node:test";
import assert from "node:assert/strict";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { InMemoryTransport } from "@modelcontextprotocol/sdk/inMemory.js";
import { Runtime, TOOLS } from "../src/tools.js";
import { splitResult } from "../src/agent/carry.js";

// Minimal 1x1 PNG buffer (valid IHDR so imageSize() reads 1x1 image/png).
const TINY_PNG = Buffer.from(
  "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489" +
  "0000000a49444154789c63000100000500010d0a2db40000000049454e44ae426082",
  "hex",
);

function fakeExecutor({ axText = "1 standard window\n\t2 button OK", failAx = false } = {}) {
  return {
    concurrent: true,
    ax: async () => { if (failAx) throw new Error("app not running"); return axText; },
    frame: async () => TINY_PNG,
    click: async () => "clicked",
    type: async () => {},
    key: async () => {},
    hash: async () => "h1",
    reset: async () => {},
    close: async () => {},
  };
}

function makeRuntime(mode, executorOpts) {
  return new Runtime(
    { mcpOutputMode: mode, pollMs: 10, logDir: "/tmp", provider: { name: "fake" }, executor: { backend: "native" } },
    { executor: fakeExecutor(executorOpts), vision: {}, log: () => {} },
  );
}

async function connect(rt) {
  const [a, b] = InMemoryTransport.createLinkedPair();
  const server = rt.server("test-client", "session:1");
  await server.connect(b);
  const client = new Client({ name: "test-client", version: "1" });
  await client.connect(a);
  return { client, close: async () => { await client.close(); await server.close(); } };
}

test("TOOLS declare outputSchema for observe and act", () => {
  for (const name of ["observe", "act"]) {
    const tool = TOOLS.find((t) => t.name === name);
    assert.ok(tool?.outputSchema, `${name} declares outputSchema`);
    assert.equal(tool.outputSchema.type, "object");
  }
});

test("compatible mode (default): observe and act return full text + structuredContent, validated by MCP SDK", async () => {
  const rt = makeRuntime("compatible");
  const { client, close } = await connect(rt);
  try {
    const listed = await client.listTools();
    assert.deepEqual(listed.tools.map((t) => t.name), ["observe", "act", "list_apps", "search_actions", "get_action_guide", "execute_action"]);
    assert.ok(listed.tools.every((t) => t.outputSchema?.type === "object"));

    const obs = await client.callTool({ name: "observe", arguments: { app: "Calculator", screenshot: true } });
    assert.ok(!obs.isError);
    assert.equal(obs.content[0].text, "1 standard window\n\t2 button OK");
    assert.equal(obs.content.length, 3, "text + screenshot size note + image");
    assert.equal(obs.content[2].type, "image");
    assert.deepEqual(obs.structuredContent, {
      ok: true,
      app: "Calculator",
      text: "1 standard window\n\t2 button OK",
      screenshot: { width: 1, height: 1, mime_type: "image/png" },
    });

    const actOk = await client.callTool({ name: "act", arguments: { app: "Calculator", steps: [{ type: "42" }] } });
    assert.equal(actOk.isError, false);
    const parsedOk = JSON.parse(actOk.content[0].text);
    assert.deepEqual(actOk.structuredContent, parsedOk);
    assert.equal(actOk.structuredContent.ok, true);
    assert.equal(actOk.structuredContent.events.length, 1);

    const actFail = await client.callTool({ name: "act", arguments: { app: "Calculator", steps: [{ bogus: true }] } });
    assert.equal(actFail.isError, true);
    const parsedFail = JSON.parse(actFail.content[0].text);
    assert.deepEqual(actFail.structuredContent, parsedFail);
    assert.equal(actFail.structuredContent.ok, false);
    assert.match(actFail.structuredContent.failed.error, /unknown step/);
  } finally {
    await close();
  }
});

test("compact mode: full payload only in structuredContent, short text notice, images and isError kept", async () => {
  const bigAx = Array.from({ length: 40 }, (_, i) => `${i + 1} button Item${i + 1}`).join("\n");
  const rt = makeRuntime("compact", { axText: bigAx });
  const { client, close } = await connect(rt);
  try {
    await client.listTools();

    const obs = await client.callTool({ name: "observe", arguments: { app: "Notes", screenshot: true } });
    assert.ok(!obs.isError);
    assert.match(obs.content[0].text, /^Observed Notes \(40 lines, screenshot attached\); full result is in structuredContent\.$/);
    assert.equal(obs.content.length, 3, "short notice + size note + image");
    assert.equal(obs.content[2].type, "image");
    assert.equal(obs.structuredContent.ok, true);
    assert.equal(obs.structuredContent.app, "Notes");
    assert.equal(obs.structuredContent.text, bigAx);

    const actOk = await client.callTool({ name: "act", arguments: { app: "Notes", steps: [{ type: "hi" }] } });
    assert.equal(actOk.isError, false);
    assert.match(actOk.content[0].text, /^act on Notes succeeded \(1 step, \d+ ms\); full result is in structuredContent\.$/);
    assert.throws(() => JSON.parse(actOk.content[0].text), "compact text is a notice, not JSON");
    assert.equal(actOk.structuredContent.ok, true);
    assert.equal(actOk.structuredContent.state, bigAx);

    const actFail = await client.callTool({ name: "act", arguments: { app: "Notes", steps: [{ bogus: true }] } });
    assert.equal(actFail.isError, true);
    assert.match(actFail.content[0].text, /^act on Notes failed at step 0: unknown step/);
    assert.equal(actFail.structuredContent.ok, false);
    assert.match(actFail.structuredContent.failed.error, /unknown step/);
  } finally {
    await close();
  }
});

test("caught runtime exceptions return isError + schema-valid structuredContent in both modes", async () => {
  for (const mode of ["compatible", "compact"]) {
    const rt = makeRuntime(mode, { failAx: true });
    const { client, close } = await connect(rt);
    try {
      await client.listTools();
      const r = await client.callTool({ name: "observe", arguments: { app: "Ghost" } });
      assert.equal(r.isError, true);
      assert.match(r.content[0].text, /openskydive observe failed: app not running/);
      assert.deepEqual(r.structuredContent, { ok: false, app: "Ghost", error: "app not running" });
    } finally {
      await close();
    }
  }
});

test("carry.splitResult reads structuredContent when runtime runs in compact mode", async () => {
  const rt = makeRuntime("compact", { axText: "1 button Go" });
  const obs = await rt.call("observe", { app: "Notes" }, "test");
  assert.deepEqual(splitResult("observe", { app: "Notes" }, obs), { text: "ok: state of Notes follows", state: "1 button Go" });

  const act = await rt.call("act", { app: "Notes", steps: [{ type: "x" }] }, "test");
  const split = splitResult("act", { app: "Notes" }, act);
  assert.match(split.text, /^ok: typed \(\d+ ms\)$/);
  assert.equal(split.state, "1 button Go");
});
