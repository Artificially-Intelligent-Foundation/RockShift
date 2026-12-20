// A live planner's video counts as a look (verify.js sawLive): a frame of an app sent into the session after
// the run last changed that app clears the "observe before you answer" check; an older frame does not.
import { test } from "node:test";
import assert from "node:assert/strict";
import { Verifier } from "../src/agent/verify.js";

const tools = [{ function: { name: "observe" } }];
const result = (name, app) => ({ call: { function: { name, arguments: JSON.stringify({ app }) } }, text: "ok" });

test("a frame sent after the change lets the answer stand", async () => {
  const v = new Verifier({ actFirst: true });
  v.note([result("open_app", "Calculator"), result("type_text", "Calculator")]);
  const seenAt = new Map([["calculator", v.changedAt.get("calculator") + 1]]);
  assert.equal(await v.review(tools, null, "5499", seenAt), null);
});

test("a frame from before the change, or no video, still asks for a look", async () => {
  const v = new Verifier({ actFirst: true });
  v.note([result("type_text", "Calculator")]);
  const stale = new Map([["calculator", v.changedAt.get("calculator") - 1]]);
  assert.match((await v.review(tools, null, "5499", stale))?.push ?? "", /^Before you answer, check the result yourself/);
  const chat = new Verifier();
  chat.note([result("type_text", "Calculator")]);
  assert.match((await chat.review(tools, null, "5499"))?.push ?? "", /^Before you answer/);
});
