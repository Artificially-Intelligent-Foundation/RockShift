// Live video turned on in Settings > Model (agent.realtime true, agent.provider a realtime provider) is the
// planner for signed-out and signed-in users alike: it runs on the user's own Gemini key, so the hosted
// default of a signed-in account does not override it. Turned off, the hosted default plans again.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { RunManager } from "../src/agent/runs.js";
import { RealtimeBrain } from "../src/agent/realtime.js";
import { modelStatus } from "../src/status.js";

const LOCAL = { name: "local-qwen4", baseUrl: "http://127.0.0.1:1/v1", model: "qwen4", convention: "norm1000" };
// What the app writes: no baseUrl (or an empty one), the key from the Keychain / Credential Manager.
const LIVE = { name: "gemini-live", baseUrl: "", realtime: "gemini-live", model: "gemini-3.1-flash-live-preview", convention: "norm1000", stream: true };
const ON = { decider: "local", provider: "gemini-live", realtime: true };

async function setup({ agent }) {
  const dir = mkdtempSync(join(tmpdir(), "osd-live-"));
  const file = join(dir, "config.json");
  writeFileSync(file, JSON.stringify({ provider: LOCAL.name, providers: [LOCAL, LIVE], agent }));
  const cfg = { file, provider: { ...LOCAL }, providers: [{ ...LOCAL }, { ...LIVE }], agent, logDir: dir };
  return new RunManager({ cfg, log() {}, engine: { x: {} } });
}

test("live video on: the configured Live provider plans with a realtime brain", async () => {
  const runs = await setup({ agent: ON, signIn: false });
  assert.equal(runs.deciderInfo().provider, "gemini-live");
  const brain = runs.brain(runs.provider(undefined, ON), ON);
  assert.ok(brain instanceof RealtimeBrain);
  assert.match(brain.url, /^wss:\/\/generativelanguage\.googleapis\.com\//, "an empty baseUrl falls back to the Live endpoint");
});

test("live video on: the Live provider takes precedence", async () => {
  const runs = await setup({ agent: ON, signIn: true });
  assert.equal(runs.deciderInfo().provider, "gemini-live");
});

test("live video off: the configured provider plans and a realtime pick is refused", async () => {
  const off = { ...ON, realtime: false };
  const runs = await setup({ agent: off, signIn: true });
  assert.equal(runs.deciderInfo().provider, LOCAL.name);
  assert.throws(() => runs.brain({ ...LIVE }, off), /enable agent.realtime/);
});

test("live video on: the model status (command bar Agent label) names the Live model, not the hosted one", async () => {
  const runs = await setup({ agent: ON, signIn: true });
  const a = modelStatus(runs.rt).agent;
  assert.deepEqual([a.provider, a.kind], ["gemini-live", "streaming"]);
});
