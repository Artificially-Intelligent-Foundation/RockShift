// The hosted Mars-2.0 Flare is the product default (founder 2026-12-21, docs/account.md "Default model"): signed
// out with only the built-in Qwen4 preset, a task asks for sign-in (code no_model); a model the user set up keeps
// working signed out.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { CLOUD_PROVIDER } from "../src/legacy-provider.js";
import { DEFAULT_PROVIDER } from "../src/config.js";
import { RunManager } from "../src/agent/runs.js";
import { plannerName, ownPlanner, isPreset } from "../src/agent/planner-pick.js";
import { modelStatus } from "../src/status.js";
import { Reach } from "../src/agent/reach.js";

const OWN = { name: "my-key", baseUrl: "https://api.example.com/v1", model: "m", apiKey: "sk-test" };
const signedOut = { token: null, hostedProvider: () => null, hostedGap: () => null };

function rt({ providers = [{ ...DEFAULT_PROVIDER }], provider, agent = {}, account = signedOut, explicitProvider } = {}) {
  const dir = mkdtempSync(join(tmpdir(), "osd-pick-"));
  const cfg = { providers, provider: provider ?? providers[0], agent, logDir: dir, explicitProvider };
  return { cfg, account, log() {}, engine: { x: {} } };
}

const down = () => { const r = new Reach(async () => false); return r; };
const up = (p) => { const r = new Reach(async () => true); r.mark(p, true); return r; };

test("the shipped preset is recognised; an edited one is the user's own", () => {
  assert.equal(isPreset({ ...DEFAULT_PROVIDER }), true);
  assert.equal(isPreset({ ...DEFAULT_PROVIDER, baseUrl: "http://127.0.0.1:11434/v1" }), false);
  assert.equal(ownPlanner(rt({ providers: [{ ...DEFAULT_PROVIDER, model: "llama" }] }).cfg, {}, down()), DEFAULT_PROVIDER.name);
});

test("an unavailable default reports that no planner is connected", async () => {
  const r = rt();
  assert.equal(plannerName(r, {}, down()), DEFAULT_PROVIDER.name);
  const runs = new RunManager(r);
  runs.reach = down();
  runs.reach.mark(r.cfg.provider, false);
  assert.equal(runs.plannerUsable({}), false);
  const run = runs.start("open Calculator");
  await run.closed;
  assert.equal(run.result.code, "no_agent");
  assert.match(run.result.text, /Configure your own model/);
  assert.equal(modelStatus(r, {}, runs.channel).agent.provider, "mcp");
});

test("signed out, a model the user set up keeps the task: own key, a menu pick, a running preset, OPENSKYDIVE_PROVIDER", () => {
  assert.equal(plannerName(rt({ providers: [OWN, { ...DEFAULT_PROVIDER }] }), {}, down()), "my-key");
  assert.equal(plannerName(rt({ agent: { provider: DEFAULT_PROVIDER.name } }), {}, down()), DEFAULT_PROVIDER.name);
  const r = rt();
  assert.equal(plannerName(r, {}, up(r.cfg.provider)), DEFAULT_PROVIDER.name);
  assert.equal(plannerName(rt({ explicitProvider: true }), {}, down()), DEFAULT_PROVIDER.name);
});

test("signed in without a hosted model, or with no account feature, the configured provider stays", () => {
  const noPlan = { token: "osd_x", hostedProvider: () => null, hostedGap: () => "no_plan" };
  assert.equal(plannerName(rt({ account: noPlan }), {}, down()), DEFAULT_PROVIDER.name);
  assert.equal(plannerName(rt({ account: null }), {}, down()), DEFAULT_PROVIDER.name);
});

test("a saved account does not override the configured planner", () => {
  const hosted = { token: "osd_x", hostedProvider: (p) => p ?? CLOUD_PROVIDER, hostedGap: () => null };
  assert.equal(plannerName(rt({ account: hosted }), {}, down()), DEFAULT_PROVIDER.name);
});
