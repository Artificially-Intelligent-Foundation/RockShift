// RealtimeBrain.turn against a scripted Live socket: text of an interrupted generation is dropped, and a
// silent session gets one nudge, then fails the turn instead of hanging until the server closes it.
import { test } from "node:test";
import assert from "node:assert/strict";
import { RealtimeBrain, NUDGE } from "../src/agent/realtime.js";

// A brain with an open fake socket; `script(msg, brain)` answers each message the brain sends.
function live(script, idleMs = 40) {
  const b = new RealtimeBrain({ name: "rt", model: "m", video: false, idleMs });
  b.out = [];
  b.ws = { readyState: 1, send: (m) => { const v = JSON.parse(m); b.out.push(v); setImmediate(() => script(v, b)); }, close() {} };
  return b;
}
const say = (b, text, done = true) => b.handlers?.({ serverContent: { outputTranscription: { text }, ...(done && { turnComplete: true }) } });
const turn = (b) => b.turn({ messages: [{ role: "user", content: "go" }], tools: [] });

test("text said before an interruption is not part of the answer", async () => {
  const b = live((v, b) => {
    say(b, "I have alre", false);
    b.handlers?.({ serverContent: { interrupted: true } });
    b.handlers?.({ serverContent: { turnComplete: true } });
    say(b, "Done.");
  });
  const r = await turn(b);
  assert.equal(r.text, "Done.");
});

test("a silent session gets one nudge, and its answer ends the turn", async () => {
  const b = live((v, b) => { if (v.clientContent?.turns[0].parts[0].text === NUDGE) say(b, "Continuing."); });
  const r = await turn(b);
  assert.equal(r.text, "Continuing.");
  assert.equal(b.out.filter((m) => m.clientContent?.turns[0].parts[0].text === NUDGE).length, 1);
});

test("a session that stays silent after the nudge fails the turn", async () => {
  const b = live(() => {});
  await assert.rejects(turn(b), /rt: no answer for/);
});

test("without a global WebSocket (Node 20) the turn says Live needs Node 22", async () => {
  const saved = globalThis.WebSocket;
  globalThis.WebSocket = undefined;
  try {
    const b = new RealtimeBrain({ name: "rt", model: "m", video: false });
    await assert.rejects(b.turn({ messages: [{ role: "user", content: "go" }], tools: [] }), /rt: live video needs Node 22 or later/);
  } finally { globalThis.WebSocket = saved; }
});
