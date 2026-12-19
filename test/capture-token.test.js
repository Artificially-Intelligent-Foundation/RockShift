import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { parseCaptureToken, isCaptureToken, formatCaptureToken, assertCaptureFresh } from "../src/capture-token.js";
import { elementTargets } from "../src/stepargs.js";
import { Engine } from "../src/engine.js";
import { NativeExecutor } from "../src/executor/native.js";
import { observeApp } from "../src/screentext.js";

describe("snapshot-scoped element tokens and capture_id", () => {
  it("parses and formats valid tokens and rejects non-tokens", () => {
    assert.deepEqual(parseCaptureToken("c1:0"), { captureId: "c1", index: 0 });
    assert.deepEqual(parseCaptureToken(" c42:17 "), { captureId: "c42", index: 17 });
    assert.equal(formatCaptureToken("c7", 17), "c7:17");
    assert.equal(isCaptureToken("c7:17"), true);
    assert.equal(isCaptureToken("17"), false);
    assert.equal(isCaptureToken("num1Button"), false);
    assert.equal(isCaptureToken("c:17"), false);
  });

  it("rejects stale capture_id before acting", () => {
    assert.doesNotThrow(() => assertCaptureFresh("c7", "c7", "c7:17"));
    assert.doesNotThrow(() => assertCaptureFresh("c7", null, "c7:17"));
    assert.throws(() => assertCaptureFresh("c7", "c9", "c7:17"), /stale snapshot target.*"c7".*"c9"/);
  });

  it("resolves fresh tokens through elementTargets and fails fast on stale ones", async () => {
    const fake = { supportsTokens: true, lastCaptureId: () => "c7" };
    const resolve = elementTargets(fake, "Calc");
    assert.equal(await resolve("c7:17"), "c7:17");
    await assert.rejects(() => resolve("c6:17"), /stale snapshot target/);

    const legacy = { supportsTokens: false, lastCaptureId: () => "c7" };
    assert.equal(await elementTargets(legacy, "Calc")("c7:17"), 17);
  });

  it("propagates capture_id from NativeExecutor.ax through observeApp and Engine.plan", async () => {
    let seq = 0;
    const seen = [];
    const fakeClient = {
      connected: true,
      async call(op, args) {
        seen.push({ op, args });
        if (op === "ax") return { text: "0 window Calc\n\t1 button 5", capture_id: `c${++seq}` };
        if (op === "click") return { route: "ax", effect: "confirmed" };
        return {};
      },
      close() {},
    };
    const ex = new NativeExecutor({}, () => {}, { client: fakeClient, verify: null, canvasClick: null, cdp: null, names: { resolve: async (a) => a } });
    const obs = await observeApp(ex, { app: "Calc" });
    assert.equal(obs.capture_id, "c1");

    const eng = new Engine(ex, {});
    const ok = await eng.plan({ app: "Calc", steps: [{ click: "c1:1" }], state: "none" });
    assert.equal(ok.ok, true);
    assert.equal(ok.capture_id, "c1");
    assert.equal(seen.find((s) => s.op === "click").args.target, "c1:1");

    // A fresh observe bumps capture_id to c2; using c1:1 now fails fast as stale.
    await observeApp(ex, { app: "Calc" });
    assert.equal(ex.lastCaptureId("Calc"), "c2");
    const stale = await eng.plan({ app: "Calc", steps: [{ click: "c1:1" }], state: "none" });
    assert.equal(stale.ok, false);
    assert.match(stale.failed.error, /stale snapshot target/);
  });
});
