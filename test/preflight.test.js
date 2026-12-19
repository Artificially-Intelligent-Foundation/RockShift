import test from "node:test";
import assert from "node:assert/strict";
import { AgentRun } from "../src/agent/loop.js";
import { preflightFor } from "../src/agent/preflight.js";

test("AgentRun preflight failure stops before calling the planner model", async () => {
  let brainCalled = 0;
  const events = [];
  const run = new AgentRun({
    id: "run-preflight-fail",
    instruction: "Open Calculator",
    brain: {
      turn: async () => {
        brainCalled++;
        return { text: "should not run", toolCalls: [], ms: 1 };
      },
    },
    rt: { call: async () => ({ content: [] }) },
    emit: (e) => events.push(e),
    preflight: async () => ({
      ok: false,
      code: "not_ready",
      message: "OpenSkydive helper is not ready.",
    }),
  });

  const result = await run.start();
  assert.equal(brainCalled, 0, "planner brain must not be called when preflight fails");
  assert.equal(result.ok, false);
  assert.equal(result.code, "not_ready");
  assert.equal(result.turns, 0);
  const fin = events.find((e) => e.type === "final");
  assert.ok(fin, "final event must be emitted");
  assert.equal(fin.ok, false);
  assert.equal(fin.code, "not_ready");
  assert.match(fin.text, /helper is not ready/i);
});

test("AgentRun preflight success proceeds to planner turn", async () => {
  let brainCalled = 0;
  const run = new AgentRun({
    id: "run-preflight-ok",
    instruction: "Say hello",
    brain: {
      turn: async () => {
        brainCalled++;
        return { text: "Hello!", toolCalls: [], ms: 1 };
      },
    },
    rt: { call: async () => ({ content: [] }) },
    emit: () => {},
    preflight: async () => ({ ok: true }),
  });

  const result = await run.start();
  assert.equal(brainCalled, 1);
  assert.equal(result.ok, true);
  assert.equal(result.text, "Hello!");
});

test("preflightFor on win32 accepts medium and high integrity, rejects low, system and non-interactive", async () => {
  const check = (health) => preflightFor({ engine: { x: { client: { call: async () => health } } } }, false, "win32")();
  assert.deepEqual(await check({ interactive: true, integrity: "medium" }), { ok: true });
  assert.deepEqual(await check({ interactive: true, integrity: "high" }), { ok: true });
  const low = await check({ interactive: true, integrity: "low" });
  assert.equal(low.ok, false);
  assert.equal(low.code, "permission");
  const sys = await check({ interactive: true, integrity: "system" });
  assert.equal(sys.ok, false);
  assert.equal(sys.code, "permission");
  const nonInteractive = await check({ interactive: false, integrity: "medium" });
  assert.equal(nonInteractive.ok, false);
  assert.equal(nonInteractive.code, "permission");
});
