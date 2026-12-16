import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { agyArgs, turnText, userLine, registerMcp, agentFile } from "../src/channel/antigravity.js";
import { instructions, systemPrompt } from "../src/channel/instructions.js";
import { INSTRUCTIONS } from "../src/channel/bridge.js";
import { SYSTEM_PROMPT } from "../src/channel/launch.js";

test("every decider reads one instruction text; only the platform's words differ", () => {
  const mac = instructions("darwin");
  const win = instructions("win32");
  assert.match(mac, /on this Mac\./);
  assert.match(mac, /in Notes: a new note/);
  assert.match(win, /on this Windows PC\./);
  assert.match(win, /Paint, `mspaint\.exe`/);
  // The rules after the drawing paragraph are the same on both.
  const tail = (t) => t.slice(t.indexOf("Prefer one act call"));
  const macNames = "An app is named by its bundle id, its name or part of its name (剪映 is 剪映专业版, bundle id com.lemon.lvpro).";
  const winNames = "An app is named by its image name (mspaint.exe), its Start menu name or part of it (剪映 is 剪映专业版, 画图 is Paint) or its AppUserModelID.";
  assert.ok(mac.includes(macNames) && win.includes(winNames));
  // The Excel content steps (write, chart, note) exist only on macOS.
  const macSheet = mac.slice(mac.indexOf("\nSpreadsheets in Microsoft Excel"), mac.indexOf(" " + macNames));
  assert.match(macSheet, /act_together runs such plans at the same time/);
  assert.doesNotMatch(win, /Spreadsheets in Microsoft Excel/);
  assert.equal(tail(win).replace(/剪映 on a Mac/g, "剪映").replace(winNames, macNames), tail(mac).replace(macSheet, ""));
  // OpenSkydive's Settings window exists only in the macOS app.
  assert.match(mac, /call open_settings/);
  assert.doesNotMatch(win, /open_settings/);
  assert.equal(INSTRUCTIONS, instructions());
  assert.equal(SYSTEM_PROMPT, systemPrompt());
  assert.match(systemPrompt("win32"), /decider on the user's Windows PC\./);
});

test("agy runs one stream-json session with every tool call allowed, low effort by default", () => {
  const a = agyArgs([], { model: "gemini-4-neon-low" });
  assert.deepEqual(a.slice(0, 4), ["--input-format", "stream-json", "--output-format", "stream-json"]);
  assert.ok(a.includes("--dangerously-skip-permissions"));
  assert.deepEqual(a.slice(a.indexOf("--model"), a.indexOf("--model") + 2), ["--model", "gemini-4-neon-low"]);
  assert.deepEqual(a.slice(a.indexOf("--effort"), a.indexOf("--effort") + 2), ["--effort", "low"]);
  assert.equal(a.at(-1), "--print="); // -p would take the next flag as its prompt
  const own = agyArgs(["--model", "x", "--effort", "high"], { model: "y" });
  assert.equal(own.filter((v) => v === "--model").length, 1);
  assert.equal(own.filter((v) => v === "--effort").length, 1);
  assert.ok(!agyArgs([], { effort: "default" }).includes("--effort"));
});

test("agy runs as a custom agent whose system prompt is the Claude decider's system prompt and server instructions", () => {
  const md = agentFile("win32");
  assert.match(md, /^---\nname: openskydive-decider\n[\s\S]*excludeDefaultComponents: true\ninheritMcp: true\n---\n# /);
  assert.ok(md.includes(systemPrompt("win32")));
  assert.ok(md.includes(instructions("win32")));
  const a = agyArgs([]);
  assert.deepEqual(a.slice(a.indexOf("--agent"), a.indexOf("--agent") + 2), ["--agent", "openskydive-decider"]);
  assert.equal(agyArgs(["--agent", "x"]).filter((v) => v === "--agent").length, 1);
});

test("each task or correction is one turn with the channel text Claude Code gets", () => {
  const task = { type: "task", run_id: "r1", thread_id: "t1", text: "画一只鹈鹕" };
  assert.equal(turnText(task), '<channel source="openskydive" run_id="r1" kind="task" thread_id="t1">\n画一只鹈鹕\n</channel>');
  assert.match(turnText({ type: "steer", run_id: "r1", text: "停" }), /^<channel [^>]*kind="steer">\nCorrection for the task in progress:\n停\n<\/channel>$/);
});

test("turns go to agy as one NDJSON user event per line", () => {
  const line = userLine("a\nb");
  assert.ok(line.endsWith("\n"));
  assert.equal(line.split("\n").length, 2);
  assert.deepEqual(JSON.parse(line), { event: "user", message: { role: "user", content: "a\nb" } });
});

test("the tools-only channel bridge is agy's openskydive-decider MCP server, on the service's port", () => {
  const calls = [];
  registerMcp("agy", { run: (cmd, args) => calls.push([cmd, args]), env: { OPENSKYDIVE_PORT: "18796" } });
  const [cmd, args] = calls[0];
  assert.equal(cmd, "agy");
  assert.deepEqual(args.slice(0, 5), ["mcp", "add", "--env", "OPENSKYDIVE_PORT=18796", "openskydive-decider"]);
  assert.deepEqual(args.slice(-3).slice(1), ["channel", "--tools-only"]);
  assert.ok(args.includes("--"));
  // The bridge serves its tools without attaching when asked to.
  assert.match(readFileSync(new URL("../src/channel/bridge.js", import.meta.url), "utf8"), /if \(attach\) follow\(\)/);
});
