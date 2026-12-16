import { test } from "node:test";
import assert from "node:assert/strict";
import { FakeExecutor } from "./fake-llm.js";
import { Engine } from "../src/engine.js";
import { guardedApp, keyboardRefusal } from "../src/keyguard.js";

test("WeChat is recognised by bundle id, name and app path", () => {
  for (const app of ["com.tencent.xinWeChat", "WeChat", "微信", "Weixin", "/Applications/WeChat.app"]) {
    assert.equal(guardedApp(app), "WeChat", app);
  }
  for (const app of ["Notes", "com.apple.Notes", "WeChatHelperTool", "", undefined]) assert.equal(guardedApp(app), null, String(app));
});

test("only keyboard steps are refused in a guarded app", () => {
  assert.equal(keyboardRefusal("WeChat", [{ click: [1, 2] }, { scroll: { target: [1, 1], direction: "down" } }]), null);
  assert.equal(keyboardRefusal("Notes", [{ type: "hi" }, { key: "Return" }]), null);
  const r = keyboardRefusal("WeChat", [{ click: [346, 2020] }, { type: "你好" }, { key: "Return" }]);
  assert.equal(r.i, 1);
  assert.match(r.error, /logs the account out/);
  assert.equal(keyboardRefusal("com.tencent.xinWeChat", [{ key: "cmd+v" }]).i, 0);
});

test("a WeChat plan with typing runs no step at all, not even the clicks before it", async () => {
  const x = new FakeExecutor();
  const calls = [];
  for (const m of ["click", "type", "key"]) {
    const orig = x[m]?.bind(x);
    x[m] = async (...a) => { calls.push(m); return orig ? orig(...a) : "ok"; };
  }
  const steps = [{ click: [346, 2020] }, { click: [1500, 2560] }, { type: "你好" }, { key: "Return" }];
  const res = await new Engine(x, null).plan({ app: "WeChat", steps });
  assert.equal(res.ok, false);
  assert.equal(res.failed.i, 2);
  assert.match(res.failed.error, /does not type or press keys in WeChat/);
  assert.deepEqual(calls, []);
});

test("a click-only WeChat plan still runs", async () => {
  const res = await new Engine(new FakeExecutor(), null).plan({ app: "WeChat", steps: [{ click: [346, 2020] }] });
  assert.equal(res.ok, true);
});
