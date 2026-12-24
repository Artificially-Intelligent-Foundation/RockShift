import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Thread } from "../src/agent/thread.js";
import { AgentMemory, embeddingContext } from "../src/agent/memory.js";
import { systemPrompt } from "../src/agent/settings.js";

const when = (date, h, m = 0) => { const d = new Date(date); d.setHours(h, m, 0, 0); return d.getTime(); };

function remembered(mem, thread, at, instruction, args, answer = "Opened it.") {
  thread.push({ role: "user", content: instruction }, { kind: "instruction", run: "r1", at });
  thread.push({
    role: "assistant", content: "",
    tool_calls: [
      { id: "c1", type: "function", function: { name: "open_app", arguments: JSON.stringify(args) } },
      { id: "c2", type: "function", function: { name: "click", arguments: JSON.stringify({ app: args.app, element: 7 }) } },
    ],
  }, { kind: "calls", run: "r1", at });
  thread.push({ role: "tool", tool_call_id: "c1", content: "ok: opened" }, { kind: "result", run: "r1", at: at + 1000 });
  thread.push({ role: "tool", tool_call_id: "c2", content: "ok: clicked" }, { kind: "result", run: "r1", at: at + 1001 });
  mem.remember({
    id: "r1", instruction, said: [instruction], thread, threadId: thread.id, appsUsed: new Set([args.app]),
    result: { ok: true, state: "done", text: answer },
  });
}

test("memory entries keep local time, actions and apps for the planner prompt", () => {
  const mem = new AgentMemory(mkdtempSync(join(tmpdir(), "osd-mem-")));
  const t = new Thread();
  const at = when(Date.now(), 21, 14);
  remembered(mem, t, at, "open the polko website", { app: "Safari", url: "https://polko.example" });
  const [run] = mem.load();
  assert.deepEqual(run.facts, ["Visited https://polko.example in Safari — opened"]);
  assert.equal(run.actions, undefined, "raw clicks stay out of memory");
  assert.deepEqual(run.apps, ["Safari"]);
  const p = systemPrompt({}, mem);
  assert.match(p, /\d{4}-\d\d-\d\d 21:14 "open the polko website" \[Visited https:\/\/polko\.example in Safari — opened\] -> Opened it\./);
});

test("an older task is recalled by words and time ('the polko website we did last night')", () => {
  const mem = new AgentMemory(mkdtempSync(join(tmpdir(), "osd-mem-")));
  const yesterday = new Date();
  yesterday.setDate(yesterday.getDate() - 1);
  const at = when(yesterday, 21, 14);
  remembered(mem, new Thread(), at, "open the polko website", { app: "Safari", url: "https://polko.example" });
  // Another older task stays out of the recall.
  remembered(mem, new Thread(), at - 86400000, "open the bank website", { app: "Safari", url: "https://bank.example" }, "Opened.");
  const p = systemPrompt({}, [], "please open the polko website we did last night", mem);
  assert.match(p, /Earlier tasks that may match this request/);
  assert.match(p, /Visited https:\/\/polko\.example in Safari/);
  assert.doesNotMatch(p, /bank\.example/);
});

test("observations of earlier threads survive a new thread and match by keyword", () => {
  const mem = new AgentMemory(mkdtempSync(join(tmpdir(), "osd-mem-")));
  const old = { id: "old-thread", observations: "Date: 2026-12-23\n* 🔴 (21:00) User: \"open the polko website\"\n* ✅ (21:01) Polko shows a widget", currentTask: "", lastActive: when(Date.now(), 21, 1) };
  mem.saveThread(old);
  mem.saveThread({ id: "new-thread", observations: "Date: 2026-12-24\n* 🟡 (09:00) Other work", currentTask: "", lastActive: Date.now() });
  assert.equal(mem.loadThread().id, "new-thread");
  assert.equal(mem.loadArchived()[0].id, "old-thread");
  const p = systemPrompt({}, [], "open the polko website we did last night", mem);
  assert.match(p, /Earlier notes that may match this request/);
  assert.match(p, /polko website/);
});

test("semantic recall discovers an embedding model, caches vectors and returns related work", async () => {
  const { createServer } = await import("node:http");
  const calls = [];
  let modelAsked = null;
  const srv = createServer(async (req, res) => {
    if (req.method === "GET" && req.url === "/v1/models") {
      res.writeHead(200, { "content-type": "application/json" }).end(JSON.stringify({ data: [{ id: "chat-model" }, { id: "text-embedding-test" }] }));
      return;
    }
    let raw = "";
    for await (const c of req) raw += c;
    const body = JSON.parse(raw || "{}");
    calls.push(body);
    modelAsked = body.model;
    const data = (body.input ?? []).map((text, index) => {
      const t = text.toLowerCase();
      const vec = /store|browsed/.test(t) || t.includes("polko") ? [1, 0] : t.includes("bank") ? [0, 1] : [0.6, 0.8];
      return { index, embedding: vec };
    });
    res.writeHead(200, { "content-type": "application/json" }).end(JSON.stringify({ data }));
  });
  await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
  try {
    const dir = mkdtempSync(join(tmpdir(), "osd-emb-"));
    const mem = new AgentMemory(dir, { embedding: () => ({ baseUrl: `http://127.0.0.1:${srv.address().port}/v1` }) });
    const yesterday = new Date();
    yesterday.setDate(yesterday.getDate() - 1);
    remembered(mem, new Thread(), when(yesterday, 21, 14), "open the polko website", { app: "Safari", url: "https://polko.example" });
    remembered(mem, new Thread(), when(yesterday, 10, 0), "check the bank balance", { app: "Safari", url: "https://bank.example" }, "Balance 10.");
    const hits = await mem.semanticRecall("where I browsed a store", new Set());
    assert.equal(modelAsked, "text-embedding-test", "model discovered from /models");
    assert.equal(hits.length, 1);
    assert.match(hits[0].instruction, /polko/);
    const firstBatch = calls.length;
    const again = await mem.semanticRecall("where I browsed a store", new Set());
    assert.equal(again.length, 1);
    assert.equal(calls.length, firstBatch + 1, "cached vectors: only the query is embedded again");
    const prompt = await embeddingContext(mem, "where I browsed a store", []);
    assert.match(prompt, /Related earlier tasks/);
    assert.match(prompt, /Visited https:\/\/polko\.example/);
    assert.doesNotMatch(prompt, /bank\.example/);
  } finally {
    await new Promise((ok) => { srv.closeAllConnections?.(); srv.close(ok); });
  }
});
