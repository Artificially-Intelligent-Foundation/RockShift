import assert from "node:assert/strict";
import test from "node:test";
import { actionReview } from "../src/agent/action-review.js";

test("downloads and drafts proceed, while the controls that publish or send require confirmation", () => {
  const latest = new Map([["Safari", "1 button Download PDF\n2 button Send\n3 button Publish"]]);
  for (const element of [2, 3]) {
    assert.equal(actionReview("click", { app: "Safari", element }, { latest }), "confirm");
  }
  assert.equal(actionReview("click", { app: "Safari", element: 1 }, { latest, instructions: ["download and share the PDF"] }), "allow");
  assert.equal(actionReview("type_text", { app: "Mail", text: "Draft text" }), "allow");
  assert.equal(actionReview("press_key", { app: "Messages", key: "Return" }), "confirm");
  assert.equal(actionReview("type_text", { app: "Messages", text: "hello\n" }), "confirm");
  assert.equal(actionReview("press_key", { app: "Safari", key: "Return" }, { instructions: ["download the report"] }), "allow");
  assert.equal(actionReview("click", { app: "Safari", x: 12, y: 40 }, { instructions: ["submit the form"] }), "confirm");
});
