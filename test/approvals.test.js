import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { approve, listApproved, refusedApp } from "../src/executor/approvals.js";

const REFUSAL = "LCU: Computer Use needs the person's approval to control com.apple.calculator, and this MCP client could not show the approval prompt.";

test("refusedApp reads the bundle id from the runtime's refusal", () => {
  assert.equal(refusedApp(REFUSAL), "com.apple.calculator");
  assert.equal(refusedApp("needs the person's approval to control dev.zed.Zed. Run it"), "dev.zed.Zed");
  assert.equal(refusedApp("window not found"), null);
});

test("approve adds the app once and keeps other keys", () => {
  const path = join(mkdtempSync(join(tmpdir(), "osd-approvals-")), "sub/approvals.json");
  assert.equal(approve("com.apple.calculator", path), true);
  assert.deepEqual(listApproved(path), ["com.apple.calculator"]);
  writeFileSync(path, JSON.stringify({ other: 1, approvedBundleIdentifiers: ["com.apple.calculator"] }));
  assert.equal(approve("com.apple.calculator", path), true);
  assert.equal(approve("com.apple.TextEdit", path), true);
  const doc = JSON.parse(readFileSync(path, "utf8"));
  assert.equal(doc.other, 1);
  assert.deepEqual(doc.approvedBundleIdentifiers, ["com.apple.calculator", "com.apple.TextEdit"]);
});

test("approve refuses high-risk apps and leaves the file alone", () => {
  const path = join(mkdtempSync(join(tmpdir(), "osd-approvals-")), "approvals.json");
  assert.equal(approve("com.google.Chrome", path), false);
  assert.equal(approve("com.apple.Terminal", path), false);
  assert.deepEqual(listApproved(path), []);
});
