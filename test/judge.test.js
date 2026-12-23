// The verdict (src/agent/judge.js, verify.js): blind to the run, before/after states, tolerant parsing,
// and no way for a repeated claim to overrule a NOT DONE.
import { test } from "node:test";
import assert from "node:assert/strict";
import { FakeExecutor } from "./fake-llm.js";
import { ScriptBrain, tc } from "./fake-brain.js";
import { AgentRun } from "../src/agent/loop.js";
import { Verifier, notDone } from "../src/agent/verify.js";
import { judgeMessages, parseVerdict } from "../src/agent/judge.js";
import { Engine } from "../src/engine.js";

const rt = () => ({ run: (fn) => fn(), engine: new Engine(new FakeExecutor(), null, { pollMs: 20 }), log() {} });
const runOf = (brain, extra = {}) => new AgentRun({ id: "r", instruction: "Add a note 'Buy milk' for Friday.", brain, rt: rt(), emit() {}, judge: true, ...extra });
const isVerdict = (req) => req.messages[0].role === "system" && req.messages[0].content.startsWith("You check whether");

test("parseVerdict: the last DONE / NOT DONE line counts, markdown and labels ignored", () => {
  assert.deepEqual(parseVerdict("DONE"), { done: true });
  assert.deepEqual(parseVerdict("1. title: shown\n2. date: missing\n**NOT DONE**: the date is in the title"), { done: false, why: "the date is in the title" });
  assert.deepEqual(parseVerdict("- name: 'x' (DONE)\nVerdict: DONE"), { done: true });
  assert.deepEqual(parseVerdict("NOT DONE - no due date"), { done: false, why: "no due date" });
  assert.equal(parseVerdict("NOT DONE").why, "the screen does not show the result");
  assert.equal(parseVerdict("The task looks complete."), null, "no verdict line");
  assert.equal(parseVerdict(""), null);
  assert.equal(parseVerdict("DONEish"), null);
});

test("judgeMessages: the request and each app's BEFORE and NOW state, nothing else", () => {
  const png = Buffer.from("89504e470d0a1a0a0000000d49484452000000020000000208060000007f", "hex");
  const m = judgeMessages(["Make the chart a bar chart."], [{ app: "Slides", before: { state: "pie chart", image: png }, now: { state: "pie chart\nbar chart", image: png } }]);
  assert.equal(m.length, 2);
  const texts = m[1].content.filter((c) => c.type === "text").map((c) => c.text).join("\n");
  assert.match(texts, /"Make the chart a bar chart\."/);
  assert.match(texts, /Slides, BEFORE the work:\npie chart/);
  assert.match(texts, /Slides, NOW:\npie chart\nbar chart/);
  assert.equal(m[1].content.filter((c) => c.type === "image_url").length, 2);
  const same = { state: "s" };
  assert.equal(judgeMessages(["x"], [{ app: "A", before: same, now: same }])[1].content.filter((c) => /BEFORE/.test(c.text ?? "")).length, 0, "no BEFORE when nothing new was read");
});

test("Verifier keeps the first state before a change as BEFORE; an action's own result is never BEFORE", () => {
  const v = new Verifier();
  v.note([{ call: tc("o", "open_app", { app: "Notes" }), app: "Notes", state: "empty list", text: "ok" }]);
  v.note([{ call: tc("c", "click", { app: "Notes", element: 3 }), app: "Notes", state: "one note", text: "ok" }]);
  v.note([{ call: tc("o2", "observe", { app: "Notes" }), app: "Notes", state: "one note, titled", text: "ok" }]);
  const s = v.states.get("notes");
  assert.equal(s.before.state, "empty list");
  assert.equal(s.now.state, "one note, titled");
  const w = new Verifier();
  w.note([{ call: tc("c", "type_text", { app: "Notes", text: "x" }), app: "Notes", state: "after typing", text: "ok" }]);
  assert.equal(w.states.get("notes").before, null);
});

test("the verdict request is blind: no planner claim or tool call, the newest state of the changed app", async () => {
  const brain = new ScriptBrain([
    { calls: [tc("t", "type_text", { app: "Calculator", text: "Buy milk Friday" })] },
    { calls: [tc("o", "observe", { app: "Calculator" })] },
    { text: "I added the note for Friday." },
    { text: "1. note 'Buy milk': shown\n2. Friday: missing\nNOT DONE: Friday is typed into the title" },
    { text: "I added the note for Friday." }, // repeats its claim without acting
    { text: "NOT DONE: Friday is typed into the title" },
  ]);
  const events = [];
  const res = await runOf(brain, { emit: (e) => events.push(e) }).start();
  const verdicts = brain.requests.filter(isVerdict);
  assert.equal(verdicts.length, 2, "the repeated claim is judged again");
  const body = JSON.stringify(verdicts[0].messages);
  assert.doesNotMatch(body, /I added the note/);
  assert.doesNotMatch(body, /type_text/);
  assert.match(body, /Buy milk' for Friday/);
  assert.match(body, /Calculator, NOW/);
  assert.equal(res.ok, false);
  assert.equal(res.text, "Not done: Friday is typed into the title");
  const ev = events.filter((e) => e.type === "verdict");
  assert.deepEqual(ev.map((e) => e.done), [false, false]);
  assert.deepEqual(ev[0].apps, ["Calculator"]);
});

test("after NOT DONE, a claim that changed nothing never stands, even when the verdicts are used up", async () => {
  const v = new Verifier();
  const tools = [{ function: { name: "observe" } }];
  v.note([{ call: tc("c", "click", { app: "A", element: 1 }), app: "A", state: "s", text: "ok" }, { call: tc("o", "observe", { app: "A" }), app: "A", state: "s", text: "ok" }]);
  const said = ["do it"];
  const judge = (text) => ({ brain: new ScriptBrain([{ text }]), said });
  assert.match((await v.review(tools, judge("NOT DONE: x"), "done")).push, /not done: x/);
  v.verdicts = 2; // as if both verdicts were spent
  assert.deepEqual(await v.review(tools, judge("DONE"), "done"), { end: "Not done: x" });
});

test("a judge error or a reply without a verdict lets the answer stand, and is traced", async () => {
  const tools = [{ function: { name: "observe" } }];
  const seen = () => { const v = new Verifier(); v.note([{ call: tc("c", "click", { app: "A", element: 1 }), app: "A", state: "s", text: "ok" }, { call: tc("o", "observe", { app: "A" }), app: "A", state: "s", text: "ok" }]); return v; };
  const events = [];
  const failing = { brain: { turn: async () => { throw new Error("HTTP 500"); } }, said: ["x"], emit: (e) => events.push(e) };
  assert.equal(await seen().review(tools, failing, "done"), null);
  assert.equal(await seen().review(tools, { brain: new ScriptBrain([{ text: "Looks fine." }]), said: ["x"], emit: (e) => events.push(e) }, "done"), null);
  assert.deepEqual(events.map((e) => e.error ?? e.done), ["HTTP 500", null]);
});

test("the judge checks copied content against its source, and a source never read is not done", () => {
  const sys = judgeMessages(["Copy the table from report.pdf into a new sheet."], [])[0].content;
  assert.match(sys, /copied from a source the request names .* must match that source's state value\s+for value/s);
  assert.match(sys, /NOT DONE: the source was never read/);
  assert.match(sys, /a header\s+row shifted against its data rows is wrong/);
});

test("the judge does not count an option offered (a menu item, a dialog still open) as applied", () => {
  const sys = judgeMessages(["Make it a bar chart."], [])[0].content;
  assert.match(sys, /An option offered is not an option applied/);
  assert.match(sys, /dialog still on screen means that step has not happened/);
});

test("a run that stays not done ends in the language of the user's words", async () => {
  assert.equal(notDone("笔记只写到第一条", ["打开备忘录新建一篇《AI 每周动态》"]), "未完成：笔记只写到第一条");
  assert.equal(notDone("ノートが途中まで", ["メモに書いて"]), "Not done: ノートが途中まで");
  assert.equal(notDone("x", ["Write a note"]), "Not done: x");
  assert.equal(notDone("x"), "Not done: x");
  const v = new Verifier();
  const tools = [{ function: { name: "observe" } }];
  v.note([{ call: tc("c", "type_text", { app: "Notes", text: "AI" }), app: "Notes", state: "s", text: "ok" }, { call: tc("o", "observe", { app: "Notes" }), app: "Notes", state: "s", text: "ok" }]);
  v.verdicts = 1;
  const judge = { brain: new ScriptBrain([{ text: "NOT DONE: 正文在第一条来源处中断" }]), said: ["把五条新闻写进备忘录"] };
  assert.deepEqual(await v.review(tools, judge, "已完成"), { end: "未完成：正文在第一条来源处中断" });
  assert.match(judgeMessages(["写进备忘录"], [])[0].content, /in the language\nof the user's request/);
});
