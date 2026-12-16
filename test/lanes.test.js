import { test } from "node:test";
import assert from "node:assert/strict";
import { Lanes } from "../src/lanes.js";
import { Runtime, laneOf } from "../src/tools.js";
import { AgentRun } from "../src/agent/loop.js";
import { ScriptBrain, tc, gate } from "./fake-brain.js";

const tick = () => new Promise((ok) => setTimeout(ok, 5));

test("lanes: different keys overlap, one key runs in order", async () => {
  const lanes = new Lanes();
  const log = [];
  const a = gate();
  const b = gate();
  const p1 = lanes.run("calc", async () => { log.push("calc1 start"); await a.p; log.push("calc1 end"); });
  const p2 = lanes.run("calc", async () => { log.push("calc2"); });
  const p3 = lanes.run("text", async () => { log.push("text start"); await b.p; log.push("text end"); });
  await tick();
  assert.deepEqual(log, ["calc1 start", "text start"]);
  assert.deepEqual(lanes.snapshot(), { running: ["calc", "text"], waiting: ["calc"] });
  b.open();
  await p3;
  assert.deepEqual(log, ["calc1 start", "text start", "text end"]);
  a.open();
  await Promise.all([p1, p2]);
  assert.deepEqual(log.slice(3), ["calc1 end", "calc2"]);
});

test("lanes: an exclusive request waits for every lane and holds later ones back", async () => {
  const lanes = new Lanes();
  const log = [];
  const a = gate();
  const p1 = lanes.run("calc", async () => { await a.p; log.push("calc"); });
  const p2 = lanes.run(null, async () => { log.push("draw"); });
  const p3 = lanes.run("text", async () => { log.push("text"); });
  await tick();
  assert.deepEqual(log, []);
  a.open();
  await Promise.all([p1, p2, p3]);
  assert.deepEqual(log, ["calc", "draw", "text"]);
});

test("lanes: a failing request settles its caller and frees its lane", async () => {
  const lanes = new Lanes();
  await assert.rejects(lanes.run("calc", async () => { throw new Error("boom"); }), /boom/);
  assert.equal(await lanes.run("calc", async () => 7), 7);
  assert.deepEqual(lanes.snapshot(), { running: [], waiting: [] });
});

test("laneOf: act with a draw step runs alone; other requests run in their app's lane", () => {
  assert.deepEqual(laneOf("observe", { app: "Notes" }), { app: "Notes", exclusive: false });
  assert.deepEqual(laneOf("act", { app: "Notes", steps: [{ click: 3 }] }), { app: "Notes", exclusive: false });
  assert.deepEqual(laneOf("act", { app: "Notes", steps: [{ draw: [[[0, 0], [1, 1]]] }] }), { app: "Notes", exclusive: true });
  assert.deepEqual(laneOf("act", {}), { app: null, exclusive: false });
});

// An executor whose type() holds until its gate opens, recording what runs when.
class GatedExecutor {
  constructor({ concurrent = true } = {}) {
    this.concurrent = concurrent;
    this.log = [];
    this.gates = new Map();
  }
  hold(app) { const g = gate(); this.gates.set(app, g); return g; }
  laneKey(app) { return Promise.resolve(/calculator/i.test(app) ? "pid:1" : `pid:${app}`); }
  async type(app, text) { this.log.push(`type ${app} ${text}`); await this.gates.get(app)?.p; this.log.push(`typed ${app}`); }
  async ax(app) { return `0 window ${app}`; }
  async reset(app) { this.log.push(app ? `reset ${app}` : "reset all"); }
}

const rtWith = (x) => new Runtime({ pollMs: 5 }, { executor: x, vision: {}, log() {} });
const act = (rt, app, text) => rt.call("act", { app, steps: [{ type: text }], state: "none" }, "test");

test("runtime: acts on two apps overlap and each resets only its app", async () => {
  const x = new GatedExecutor();
  const rt = rtWith(x);
  const calc = x.hold("Calculator");
  const text = x.hold("TextEdit");
  const p1 = act(rt, "Calculator", "1");
  const p2 = act(rt, "TextEdit", "a");
  await tick();
  assert.deepEqual(x.log, ["type Calculator 1", "type TextEdit a"]);
  text.open();
  await p2;
  calc.open();
  const [r1] = await Promise.all([p1, p2]);
  assert.equal(r1.isError, false);
  assert.deepEqual(x.log.filter((l) => l.startsWith("reset")).sort(), ["reset Calculator", "reset TextEdit"]);
});

test("runtime: two names of one app share its lane", async () => {
  const x = new GatedExecutor();
  const rt = rtWith(x);
  const g = x.hold("Calculator");
  const p1 = act(rt, "Calculator", "1");
  const p2 = act(rt, "com.apple.calculator", "2");
  await tick();
  assert.deepEqual(x.log, ["type Calculator 1"]);
  g.open();
  await Promise.all([p1, p2]);
  assert.equal(x.log.indexOf("type com.apple.calculator 2") > x.log.indexOf("reset Calculator"), true);
});

test("runtime: an executor that cannot overlap keeps one request at a time and resets globally", async () => {
  const x = new GatedExecutor({ concurrent: false });
  const rt = rtWith(x);
  const g = x.hold("Calculator");
  const p1 = act(rt, "Calculator", "1");
  const p2 = act(rt, "TextEdit", "a");
  await tick();
  assert.deepEqual(x.log, ["type Calculator 1"]);
  g.open();
  await Promise.all([p1, p2]);
  assert.deepEqual(x.log, ["type Calculator 1", "typed Calculator", "reset all", "type TextEdit a", "typed TextEdit", "reset all"]);
});

test("agent: one turn's calls on two apps run at once, then reset each app once", async () => {
  const x = new GatedExecutor();
  const rt = rtWith(x);
  const calc = x.hold("Calculator");
  const brain = new ScriptBrain([
    { calls: [tc("a", "type_text", { app: "Calculator", text: "1" }), tc("b", "type_text", { app: "TextEdit", text: "a" })] },
    { text: "Done." },
  ]);
  const run = new AgentRun({ id: "r", instruction: "both", brain, rt, emit() {} });
  const done = run.start();
  await tick();
  assert.deepEqual(x.log.slice(0, 3), ["type Calculator 1", "type TextEdit a", "typed TextEdit"]);
  calc.open();
  const res = await done;
  assert.equal(res.ok, true);
  assert.deepEqual(x.log.filter((l) => l.startsWith("reset")).sort(), ["reset Calculator", "reset TextEdit"]);
});
