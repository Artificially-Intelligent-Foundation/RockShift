// pressKey (src/keyrepeat.js): a repeated key goes to the executor in one call when it can press them
// all (the macOS helper answers the count), and one by one otherwise, so no executor presses too few.
import test from "node:test";
import assert from "node:assert/strict";
import { pressKey, MAX_KEY_REPEAT } from "../src/keyrepeat.js";
import { frontStep } from "../src/keyguard.js";

const executor = (answer) => {
  const calls = [];
  return { calls, key: async (app, key, repeat) => { calls.push(repeat ?? 1); return answer(repeat); } };
};

test("a helper that presses them all gets one call", async () => {
  const x = executor((n) => (n > 1 ? n : "ok"));
  assert.equal(await pressKey(x, "Player", "Right", 30), "pressed Right 30 times");
  assert.deepEqual(x.calls, [30]);
});

test("an executor or older helper that presses once gets the rest one by one", async () => {
  for (const answer of [() => "ok", () => 1, () => undefined]) {
    const x = executor(answer);
    await pressKey(x, "Player", "Right", 4);
    assert.deepEqual(x.calls, [4, 1, 1, 1]);
  }
});

test("a single key is one plain call; a bad count is refused before any press", async () => {
  const x = executor(() => "ok");
  assert.equal(await pressKey(x, "Player", "Return"), "pressed");
  assert.deepEqual(x.calls, [1]);
  for (const n of [0, 1.5, MAX_KEY_REPEAT + 1, "3"]) await assert.rejects(pressKey(x, "Player", "Right", n), /repeat must be a whole number/);
  assert.deepEqual(x.calls, [1]);
});

test("a stop between presses ends the run and says how far it got", async () => {
  const ac = new AbortController();
  const x = { key: async () => { ac.abort(); return "ok"; } };
  await assert.rejects(pressKey(x, "Player", "Right", 5, ac.signal), /after pressing Right 1 of 5 times/);
});

test("the foreground route takes a key step with its count", () => {
  assert.equal(frontStep({ key: "Right", repeat: 3 }), true);
  assert.equal(frontStep({ key: "Right", repeat: 3 }, { window: "Doc" }), true);
  assert.equal(frontStep({ type: "a", repeat: 3 }), false);
});
