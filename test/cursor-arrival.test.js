import assert from "node:assert/strict";
import test from "node:test";
import { CursorArrival } from "../src/agent/cursor-arrival.js";

test("cursor acknowledgment is scoped to one run and expires after use", async () => {
  const pacing = new CursorArrival();
  const { id, done } = pacing.wait("run");
  assert.equal(pacing.arrive("wrong", id), false);
  assert.equal(pacing.arrive("run", id), true);
  await done;
  assert.equal(pacing.arrive("run", id), false);
});

test("cursor pacing releases on cancellation or missing acknowledgment", async () => {
  const pacing = new CursorArrival(20);
  const controller = new AbortController();
  const waiting = pacing.wait("run", controller.signal);
  controller.abort();
  await waiting.done;
  assert.equal(pacing.arrive("run", waiting.id), false);
  const missing = pacing.wait("other");
  await missing.done;
  assert.equal(pacing.arrive("other", missing.id), false);
});
