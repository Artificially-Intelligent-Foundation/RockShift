// #21: with Live video on, "打开计算器" on a Chinese Windows failed from a cold start. The planner named the app
// "Calculator" (or the Mac bundle id from the tool description), the Start menu only knows 计算器, and open_app
// still answered ok, so every later tool failed.
import { test } from "node:test";
import assert from "node:assert/strict";
import { findStartApp } from "../src/platform/win32-apps.js";
import { appParam, agentTools } from "../src/agent/tools.js";
import { notOpened } from "../src/agent/tools.js";

const lookup = async (name) => {
  let argv = null;
  await findStartApp(name, { run: (cmd, args, opts, cb) => { argv = args; cb(null, ""); } });
  return argv;
};

test("an English Store app name is also matched against AppIDs, which stay English on a localized system", async () => {
  const argv = await lookup("Calculator");
  const script = argv.at(-1);
  assert.match(script, /\$_\.AppID -like "\*\$n\*"/);
  assert.match(script, /'Calculator'$/);
});

test("a Mac bundle id is looked up by its last part", async () => {
  assert.match((await lookup("com.apple.calculator")).at(-1), /'calculator'$/);
  assert.match((await lookup("剪映")).at(-1), /'剪映'$/, "other names are unchanged");
});

test("on Windows the app parameter names Start menu names, not Mac bundle ids", () => {
  assert.doesNotMatch(appParam("win32").description, /com\.apple/);
  assert.match(appParam("win32").description, /Start menu/);
  assert.match(appParam("darwin").description, /com\.apple\.calculator/);
  const open = agentTools("win32").find((t) => t.function.name === "open_app");
  assert.equal(open.function.parameters.properties.app.description, appParam("win32").description);
});

test("open_app reports an app the helper could not find instead of ok", () => {
  assert.match(notOpened("Calculator", new Error("native ax: not-found: no running app or program named Calculator")), /^error: Calculator did not open .*计算器/);
  assert.match(notOpened("calc.exe", new Error("native ax: not-found: calc.exe started but showed no window")), /^error: calc\.exe did not open/);
  assert.equal(notOpened("Calculator", new Error("native ax: timeout")), null, "other read errors keep the ok answer");
});
