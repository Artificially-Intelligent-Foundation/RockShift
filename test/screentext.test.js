import { test } from "node:test";
import assert from "node:assert/strict";
import { axIsThin, formatScreenText, openArgs, axWithReopen, observeApp } from "../src/screentext.js";

// WeChat 4.2 as the native helper dumps it: window chrome and a menu bar, no content.
const WECHAT = [
  'Window: "Weixin", App: WeChat.',
  "0 standard window Weixin, Secondary Actions: Raise",
  "\t1 close button",
  "\t2 full screen button Help: this button also has an action to zoom the window",
  "\t\t3 container",
  "\t4 minimize button",
  "5 menu bar",
  "\t6 WeChat",
  "\t7 File",
].join("\n");
const CALC = 'Window: "Calculator", App: Calculator.\n0 standard window Calculator, ID: main\n\t17 button Description: 5, ID: Five\n18 menu bar';

test("a window with only chrome is thin; one with content is not", () => {
  assert.equal(axIsThin(WECHAT), true);
  assert.equal(axIsThin('Window: "Weixin", App: WeChat.\n0 standard window Weixin\n\t1 menu button Window sharing\n2 menu bar'), true);
  assert.equal(axIsThin(CALC), false);
  assert.equal(axIsThin(""), true);
});

test("OCR lines read top to bottom, left to right, with centre pixels", () => {
  const out = formatScreenText({
    width: 200, height: 100,
    text: [
      { text: "right", x: 100, y: 10, width: 40, height: 10 },
      { text: "left", x: 0, y: 12, width: 20, height: 10 },
      { text: "below", x: 0, y: 60, width: 20, height: 10 },
    ],
  }, "test");
  const lines = out.split("\n");
  assert.match(lines[0], /200x100 frame; test/);
  assert.deepEqual(lines.slice(1), ["[10, 17] left", "[120, 15] right", "[10, 65] below"]);
  assert.match(formatScreenText({ width: 1, height: 1, text: [] }, "x"), /no text recognized/);
});

test("open -g picks path, bundle id or name", () => {
  assert.deepEqual(openArgs("com.tencent.xinWeChat"), ["-g", "-b", "com.tencent.xinWeChat"]);
  assert.deepEqual(openArgs("/Applications/WeChat.app"), ["-g", "/Applications/WeChat.app"]);
  assert.deepEqual(openArgs("WeChat"), ["-g", "-a", "WeChat"]);
  assert.deepEqual(openArgs("Microsoft Word"), ["-g", "-a", "Microsoft Word"]);
});

test("a hidden app is reopened in the background once, then read", async () => {
  let calls = 0;
  const ran = [];
  const x = { ax: async () => { if (calls++ < 2) throw new Error("not-found: no accessible window for WeChat"); return WECHAT; } };
  const run = (cmd, args, _o, cb) => { ran.push([cmd, ...args]); cb(null, "", ""); };
  const r = await axWithReopen(x, "com.tencent.xinWeChat", { run, sleep: async () => {} });
  assert.equal(r.reopened, true);
  assert.deepEqual(ran, [["/usr/bin/open", "-g", "-b", "com.tencent.xinWeChat"]]);
  await assert.rejects(axWithReopen({ ax: async () => { throw new Error("permission: accessibility"); } }, "X", { run }), /permission/);
  assert.equal(ran.length, 1);
});

test("observe adds OCR text only when the tree is thin, or when asked", async () => {
  const shots = [];
  const fake = (ax) => ({
    ax: async () => ax,
    frame: async () => Buffer.from("frame"),
    screenText: async () => { shots.push(1); return { png: Buffer.from("ocr"), width: 10, height: 10, text: [{ text: "你好", x: 0, y: 0, width: 4, height: 2 }] }; },
  });
  const w = await observeApp(fake(WECHAT), { app: "WeChat", screenshot: true });
  assert.match(w.text, /no accessibility content\)[^]*\[2, 1\] 你好/);
  assert.equal(w.png.toString(), "ocr");
  const c = await observeApp(fake(CALC), { app: "Calculator" });
  assert.equal(c.text, CALC);
  assert.equal(c.png, null);
  assert.equal(shots.length, 1);
  assert.match((await observeApp(fake(CALC), { app: "Calculator", ocr: true })).text, /asked for/);
  assert.equal((await observeApp(fake(WECHAT), { app: "WeChat", ocr: false })).text, WECHAT);
  const noOcr = { ax: async () => WECHAT, frame: async () => Buffer.from("f") };
  assert.equal((await observeApp(noOcr, { app: "WeChat" })).text, WECHAT);
});
