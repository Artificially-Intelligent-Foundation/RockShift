import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { actionResult, fromHelperReply, resultForStep, resultForError, summarizeEffects } from "../src/action-result.js";
import { Engine } from "../src/engine.js";
import { NativeExecutor } from "../src/executor/native.js";

describe("ActionResult contract", () => {
  it("normalizes helper replies with explicit effect and legacy fields", () => {
    assert.deepEqual(
      fromHelperReply("type", { effect: "confirmed", route: "skylight", evidence: "ax readback matched" }),
      { effect: "confirmed", route: "skylight", evidence: "ax readback matched" },
    );
    assert.deepEqual(
      fromHelperReply("type", { route: "skylight", verified: true }),
      { effect: "confirmed", route: "skylight", evidence: "ax readback matched" },
    );
    assert.deepEqual(
      fromHelperReply("click", { covered: "covered by Finder" }),
      {
        effect: "suspected_noop",
        evidence: "covered by Finder",
        hint: "target point was covered by another window; verify with observe or uncover the window",
      },
    );
    assert.deepEqual(
      fromHelperReply("click", { chose: "2D Bar" }),
      { effect: "confirmed", route: "ax", evidence: 'chose "2D Bar"' },
    );
    assert.equal(fromHelperReply("key", { focusTaken: true }).route, "brief-focus");
    assert.equal(fromHelperReply("key", { focusTaken: true }).effect, "unverifiable");
  });

  it("classifies errors into refused, partial, suspected_noop and unverifiable", () => {
    assert.equal(resultForError(new Error("needs-focus: inactive editor")).effect, "refused");
    assert.equal(resultForError(new Error("permission: accessibility")).effect, "refused");
    assert.equal(resultForError(new Error("screen-locked: desktop locked")).effect, "refused");
    assert.equal(resultForError(new Error("interrupted after typing 3 of 10 characters")).effect, "partial");
    assert.equal(resultForError(new Error("skylight route landed partial text")).effect, "partial");
    assert.equal(resultForError(new Error('condition {"ax_contains":"42"} not met in 1000 ms (4 polls)')).effect, "suspected_noop");
    assert.equal(resultForError(new Error("unexpected socket reset")).effect, "unverifiable");
  });

  it("attaches ActionResult fields to Engine.plan events and rolls up plan effect", async () => {
    const fakeClient = {
      connected: true,
      async call(op) {
        if (op === "type") return { route: "skylight", effect: "confirmed", evidence: "ax readback matched", verified: true };
        if (op === "key") return { route: "skylight", effect: "unverifiable", hint: "keys have no readback" };
        if (op === "ax") return { text: "0 text Value: hello" };
        return {};
      },
      close() {},
    };
    const ex = new NativeExecutor({}, () => {}, { client: fakeClient, verify: null, canvasClick: null, cdp: null, names: { resolve: async (a) => a } });
    const eng = new Engine(ex, {});
    const res = await eng.plan({ app: "Cursor", steps: [{ type: "hello" }, { key: "Return" }], until: { ax_contains: "hello" } });
    assert.equal(res.ok, true);
    assert.equal(res.effect, "confirmed");
    assert.equal(res.events[0].effect, "confirmed");
    assert.equal(res.events[0].route, "skylight");
    assert.equal(res.events[1].effect, "unverifiable");
    assert.equal(res.events[1].route, "skylight");
    assert.equal(res.events[2].effect, "confirmed");
    assert.equal(res.events[2].route, "wait");
  });

  it("reports refused and suspected_noop on failing plans", async () => {
    const fake = {
      ax: async () => "0 window Test",
      click: async () => { throw new Error("needs-focus: no accessible scroll area"); },
      frame: async () => null,
    };
    const eng = new Engine(fake, {});
    const res = await eng.plan({ app: "Test", steps: [{ click: 1 }] });
    assert.equal(res.ok, false);
    assert.equal(res.effect, "refused");
    assert.equal(res.events[0].effect, "refused");
    assert.ok(res.events[0].hint);
  });

  it("summarizes plan effects by severity", () => {
    assert.equal(summarizeEffects([{ effect: "unverifiable" }]), "unverifiable");
    assert.equal(summarizeEffects([{ effect: "unverifiable" }, { effect: "confirmed" }]), "confirmed");
    assert.equal(summarizeEffects([{ effect: "confirmed" }, { effect: "suspected_noop" }]), "suspected_noop");
    assert.equal(summarizeEffects([{ effect: "suspected_noop" }, { effect: "partial" }]), "partial");
    assert.equal(summarizeEffects([{ effect: "partial" }, { effect: "refused" }]), "refused");
    assert.deepEqual(actionResult({ effect: "bogus" }), { effect: "unverifiable" });
    assert.equal(resultForStep({ wait: { ax_contains: "x" } }, "held after 1 poll(s)").effect, "confirmed");
  });
});
