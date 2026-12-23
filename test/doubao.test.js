// DoubaoBrain (Seed-Realtime) against a scripted socket: the run travels as instructions, a spoken cue starts
// each reply, tool results go back as tool items without a cue, and frames are JPEG at most twice a second.
import { test } from "node:test";
import assert from "node:assert/strict";
import { DoubaoBrain, CUE_NOTE } from "../src/agent/doubao.js";
import { wavPcm } from "../src/agent/doubao-cue.js";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const TOOLS = [{ type: "function", function: { name: "observe", description: "Look", parameters: { type: "object", properties: {} } } }];
const CUE = Buffer.alloc(640 * 3);

// A brain whose sockets are fakes; `script(msg, sock)` answers each message the brain sends.
function brain(script, cfg = {}) {
  const sent = [];
  class FakeSocket {
    constructor(url, opts) {
      Object.assign(this, { url, opts, readyState: 1 });
      FakeSocket.last = this;
      setImmediate(() => this.onopen?.());
    }
    send(m) { const v = JSON.parse(m); sent.push(v); setImmediate(() => script(v, this)); }
    emit(v) { this.onmessage?.({ data: JSON.stringify(v) }); }
    close() { this.readyState = 3; }
  }
  const b = new DoubaoBrain({ name: "db", apiKey: "k", idleMs: 40, ...cfg }, { WebSocket: FakeSocket, cue: async () => CUE, pace: 0 });
  return { b, sent, Sock: FakeSocket };
}
const created = (v, s) => { if (v.type === "session.create") s.emit({ type: "session.created", session: { id: "s1" } }); };
const types = (sent) => sent.map((v) => v.type);
const MSGS = [{ role: "system", content: "SYS" }, { role: "user", content: "open Calculator" }];

test("the first turn creates a session with the run as instructions and speaks the cue", async () => {
  const { b, sent, Sock } = brain((v, s) => {
    created(v, s);
    if (v.type === "input_audio_buffer.commit") {
      s.emit({ type: "response.created" });
      s.emit({ type: "response.function_call_arguments.done", items: [{ call_id: "c1", name: "observe", arguments: "{}" }] });
    }
  });
  const r = await b.turn({ messages: MSGS, tools: TOOLS });
  assert.equal(Sock.last.opts.headers["X-Api-Key"], "k");
  const create = sent[0];
  assert.equal(create.session.model, "1.3.0.0");
  assert.match(create.session.instructions, /^SYS[\s\S]*User: open Calculator[\s\S]*/);
  assert.ok(create.session.instructions.endsWith(CUE_NOTE));
  assert.deepEqual(create.session.tools[0], { type: "function", name: "observe", description: "Look", parameters: { type: "object", properties: {} } });
  assert.deepEqual(create.extension.video, { frame_format: "JPEG", frame_rate: 2 });
  assert.deepEqual(types(sent).slice(1), ["input_audio_mute.commit", "input_audio_unmute.commit", "input_audio_buffer.append", "input_audio_buffer.append", "input_audio_buffer.append", "input_audio_buffer.commit", "input_audio_mute.commit"]);
  assert.equal(r.finishReason, "tool_calls");
  assert.deepEqual(r.toolCalls, [{ id: "c1", type: "function", function: { name: "observe", arguments: "{}" } }]);
});

test("tool results go back as tool items without a cue, and the answer is this turn's text only", async () => {
  const { b, sent } = brain((v, s) => {
    created(v, s);
    if (v.type === "input_audio_buffer.commit") s.emit({ type: "response.function_call_arguments.done", items: [{ call_id: "c1", name: "observe", arguments: "{}" }] });
    if (v.type === "conversation.item.create") {
      s.emit({ type: "response.output_text.delta", delta: "Done" });
      s.emit({ type: "response.output_text.done", text: "Looking first. Done" });
    }
  });
  const messages = [...MSGS];
  await b.turn({ messages, tools: TOOLS });
  const n = sent.length;
  messages.push({ role: "assistant", content: "", tool_calls: [{ id: "c1", type: "function", function: { name: "observe", arguments: "{}" } }] });
  messages.push({ role: "tool", tool_call_id: "c1", content: "Calculator is open" });
  let streamed = "";
  const r = await b.turn({ messages, tools: TOOLS, onText: (d) => { streamed += d; } });
  assert.deepEqual(sent.slice(n), [{ type: "conversation.item.create", items: [{ call_id: "c1", role: "tool", content: [{ type: "input_text", text: "Calculator is open" }] }] }]);
  assert.equal(r.text, "Done");
  assert.equal(streamed, "Done");
  assert.equal(r.finishReason, "stop");
});

test("a new user message updates the instructions, cancels a running reply and speaks the cue", async () => {
  const { b, sent } = brain((v, s) => {
    created(v, s);
    if (v.type === "input_audio_buffer.commit") { s.emit({ type: "response.created" }); s.emit({ type: "response.output_text.done", text: "ok" }); }
    if (v.type === "response.cancel") s.emit({ type: "response.canceled" });
  });
  const messages = [...MSGS];
  await b.turn({ messages, tools: TOOLS });
  assert.equal(b.replying, true); // its voice still plays: no response.done yet
  messages.push({ role: "assistant", content: "ok" }, { role: "user", content: "now multiply by 2" });
  const n = sent.length;
  await b.turn({ messages, tools: TOOLS });
  const next = sent.slice(n);
  assert.deepEqual(types(next).slice(0, 3), ["session.update", "response.cancel", "input_audio_unmute.commit"]);
  assert.match(next[0].session.instructions, /You: ok\nUser: now multiply by 2/);
});

test("frames are JPEG only, at most one per 500 ms", async () => {
  const { b } = brain((v, s) => { created(v, s); if (v.type === "input_audio_buffer.commit") s.emit({ type: "response.output_text.done", text: "hi" }); });
  assert.equal(b.sendFrame("AAAA", "image/jpeg"), false); // no session yet
  await b.turn({ messages: MSGS, tools: TOOLS });
  assert.equal(b.sendFrame("AAAA", "image/png"), false);
  assert.equal(b.sendFrame("AAAA", "image/jpeg"), true);
  assert.equal(b.sendFrame("BBBB", "image/jpeg"), false);
  b.frameAt -= 500;
  assert.equal(b.sendFrame("BBBB", "image/jpeg"), true);
  assert.deepEqual(b.video, { fps: 1, maxWidth: 1024 });
  assert.equal(brain(() => {}, { video: { fps: 4 } }).b.video.fps, 2);
});

test("an error at setup names its code; a silent session gets one more cue, then fails", async () => {
  const denied = brain((v, s) => { if (v.type === "session.create") s.emit({ type: "error", error: { type: "Forbidden", code: "45000030", message: "requested resource not granted" } }); });
  await assert.rejects(denied.b.turn({ messages: MSGS, tools: TOOLS }), /db: 45000030 requested resource not granted/);
  const quiet = brain(created);
  await assert.rejects(quiet.b.turn({ messages: MSGS, tools: TOOLS }), /db: no answer for/);
  assert.equal(types(quiet.sent).filter((t) => t === "input_audio_buffer.commit").length, 2);
});

test("usage sums the billed vision and audio durations of response.done", () => {
  const { b } = brain(() => {});
  b.track({ type: "response.created" });
  b.track({ type: "response.done", response: { usage: { duration_details: { vision_duration_ms: 2000, audio_duration_ms: 4000 } } } });
  assert.equal(b.replying, false);
  assert.deepEqual([b.usage.turns, b.usage.visionMs, b.usage.audioMs], [1, 2000, 4000]);
});

test("wavPcm returns the samples after the data chunk", () => {
  const pcm = Buffer.from([1, 2, 3, 4]);
  const fmt = Buffer.alloc(16);
  const wav = Buffer.concat([Buffer.from("RIFF"), Buffer.alloc(4), Buffer.from("WAVEfmt "), Buffer.from([16, 0, 0, 0]), fmt, Buffer.from("data"), Buffer.from([4, 0, 0, 0]), pcm]);
  assert.deepEqual(wavPcm(wav), pcm);
  assert.throws(() => wavPcm(Buffer.from("RIFF0000WAVE")), /no data chunk/);
});

test("a provider with realtime \"doubao\" plans with a DoubaoBrain, and its run is stateful", async () => {
  const { RunManager } = await import("../src/agent/runs.js");
  const { AgentRun } = await import("../src/agent/loop.js");
  const P = { name: "doubao-live", baseUrl: "", realtime: "doubao", model: "1.3.0.0", apiKey: "k" };
  const runs = new RunManager({ cfg: { provider: P, providers: [P], agent: { realtime: true, provider: P.name }, logDir: mkdtempSync(join(tmpdir(), "osd-db-")) }, log() {}, engine: { x: {} } });
  const b = runs.brain(runs.provider(undefined, { realtime: true, provider: P.name }), { realtime: true });
  assert.ok(b instanceof DoubaoBrain);
  assert.equal(b.url, "wss://openspeech.bytedance.com/api/v3/realtime", "an empty baseUrl falls back to the Seed-Realtime endpoint");
  assert.equal(new AgentRun({ id: "r", instruction: "x", brain: b, rt: {}, emit() {} }).stateful, true);
});
