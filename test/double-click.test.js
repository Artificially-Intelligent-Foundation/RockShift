// A double click reaches the executor as count 2: the planner's click tool (double: true) and the
// engine's click step (count). Finder files open and Shortcuts library items are added on a
// double click; a single click only selects them.
import { test } from "node:test";
import assert from "node:assert/strict";
import { toPlan, agentTools, systemPromptFor } from "../src/agent/tools.js";
import { Engine } from "../src/engine.js";

test("click with double true plans a count 2 click on an element or a point", () => {
  assert.deepEqual(toPlan("click", { app: "Finder", element: 7, double: true }), { plan: { app: "Finder", steps: [{ click: 7, count: 2 }] } });
  assert.deepEqual(toPlan("click", { app: "Finder", x: 10, y: 20, double: true }), { plan: { app: "Finder", steps: [{ click: [10, 20], count: 2 }] } });
  assert.deepEqual(toPlan("click", { app: "Finder", element: 7 }), { plan: { app: "Finder", steps: [{ click: 7 }] } });
  const click = agentTools("darwin").find((t) => t.function.name === "click");
  assert.equal(click.function.parameters.properties.double.type, "boolean");
});

test("the engine passes count 2 to the executor and refuses other counts", async () => {
  const calls = [];
  const x = { click: async (app, target, opts) => { calls.push({ app, target, opts }); return "ok"; } };
  const engine = new Engine(x, null);
  assert.equal(await engine.act("Finder", { click: [5, 6], count: 2 }), "clicked");
  assert.deepEqual(calls[0], { app: "Finder", target: [5, 6], opts: { count: 2 } });
  await engine.act("Finder", { click: [5, 6], count: 1 });
  assert.equal(calls[1].opts, undefined);
  await assert.rejects(engine.act("Finder", { click: [5, 6], count: 3 }), /count must be 1 or 2/);
});

test("the rename rule names each system's file manager and edit key", () => {
  assert.match(systemPromptFor("darwin"), /Finder window\), click its name, press Return to start editing/);
  assert.match(systemPromptFor("win32"), /File Explorer\), click it, press F2/);
  assert.doesNotMatch(systemPromptFor("win32"), /Finder/);
});
