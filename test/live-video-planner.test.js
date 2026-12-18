// Live video turned on in Settings > Model (agent.realtime true, agent.provider a realtime provider) is the
// planner for signed-out and signed-in users alike: it runs on the user's own Gemini key, so the hosted
// default of a signed-in account does not override it. Turned off, the hosted default plans again.
import { test, after } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Account, CLOUD_PROVIDER } from "../src/account/index.js";
import { RunManager } from "../src/agent/runs.js";
import { RealtimeBrain } from "../src/agent/realtime.js";
import { modelStatus } from "../src/status.js";
import { fakeAccountServer } from "./fake-account-server.js";

const closers = [];
after(() => { for (const c of closers) c(); });

const LOCAL = { name: "local-qwen4", baseUrl: "http://127.0.0.1:1/v1", model: "qwen4", convention: "norm1000" };
// What the app writes: no baseUrl (or an empty one), the key from the Keychain / Credential Manager.
const LIVE = { name: "gemini-live", baseUrl: "", realtime: "gemini-live", model: "gemini-3.1-flash-live-preview", convention: "norm1000", stream: true };
const ON = { decider: "local", provider: "gemini-live", realtime: true };

async function setup({ agent, signIn }) {
  const dir = mkdtempSync(join(tmpdir(), "osd-live-"));
  const file = join(dir, "config.json");
  writeFileSync(file, JSON.stringify({ provider: LOCAL.name, providers: [LOCAL, LIVE], agent }));
  let api = "http://127.0.0.1:1";
  if (signIn) {
    const fake = await fakeAccountServer({ plan: "trial" }).start();
    closers.push(() => fake.close());
    api = fake.base;
  }
  const cfg = { file, account: { api, file: join(dir, "account.json") }, provider: { ...LOCAL }, providers: [{ ...LOCAL }, { ...LIVE }], agent, logDir: dir };
  const account = new Account({ cfg, port: 18790, deps: { playbookDir: join(dir, "playbooks") } });
  if (signIn) {
    const { url } = account.login();
    await account.callback(new URL((await fetch(url, { redirect: "manual" })).headers.get("location")).searchParams);
  }
  return new RunManager({ cfg, account, log() {}, engine: { x: {} } });
}

test("live video on: signed out, the Live provider plans with a realtime brain", async () => {
  const runs = await setup({ agent: ON, signIn: false });
  assert.equal(runs.deciderInfo().provider, "gemini-live");
  const brain = runs.brain(runs.provider(undefined, ON), ON);
  assert.ok(brain instanceof RealtimeBrain);
  assert.match(brain.url, /^wss:\/\/generativelanguage\.googleapis\.com\//, "an empty baseUrl falls back to the Live endpoint");
});

test("live video on: signed in with a plan, Live still wins over the hosted default", async () => {
  const runs = await setup({ agent: ON, signIn: true });
  assert.equal(runs.deciderInfo().provider, "gemini-live");
});

test("live video off: the hosted default plans again and a realtime pick is refused", async () => {
  const off = { ...ON, realtime: false };
  const runs = await setup({ agent: off, signIn: true });
  assert.equal(runs.deciderInfo().provider, CLOUD_PROVIDER);
  assert.throws(() => runs.brain({ ...LIVE }, off), /enable agent.realtime/);
});

test("live video on: the model status (command bar Agent label) names the Live model, not the hosted one", async () => {
  const runs = await setup({ agent: ON, signIn: true });
  const a = modelStatus(runs.rt).agent;
  assert.deepEqual([a.provider, a.kind], ["gemini-live", "streaming"]);
});
