import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { agentSettings, plannerConfig, systemPrompt, AgentMemory } from "../src/agent/settings.js";
import { parseAxLine } from "../src/executor/axframe.js";
import { toScreen } from "../src/executor/window.js";

const qwen = { name: "q", baseUrl: "http://x/v1", model: "qwen4", extraBody: { chat_template_kwargs: { reasoning_effort: "off" } } };

test("speed sets the planner's reasoning only where the provider supports it", () => {
  const s = agentSettings({ cfg: { agent: { speed: "thorough" } } });
  assert.equal(s.maxTurns, 100);
  assert.equal(plannerConfig(qwen, s).agentExtraBody.chat_template_kwargs.reasoning_effort, "high");
  const hosted = { name: "g", baseUrl: "https://g/v1", model: "gemma" };
  assert.equal(plannerConfig(hosted, s), hosted, "no unknown fields for a hosted gateway");
  assert.equal(agentSettings({ cfg: { agent: { speed: "nonsense" } } }).speed, "fast");
});

test("instructions and memory reach the system prompt; reset clears memory", () => {
  const mem = new AgentMemory(mkdtempSync(join(tmpdir(), "osd-")));
  mem.remember({ instruction: "compute 2+2", result: { text: "4", ok: true, state: "done" } });
  mem.remember({ instruction: "open Notes", said: ["open Notes", "no, Safari"], result: { text: "Stopped.", ok: false, state: "stopped" } });
  const p = systemPrompt({ instructions: "Answer in French." }, mem);
  assert.match(p, /"compute 2\+2" -> 4/);
  assert.match(p, /"open Notes \/ no, Safari" -> \(stopped by the user\)/, "stopped and steered runs are kept");
  assert.match(p, /Answer in French\./);
  mem.reset();
  assert.ok(!existsSync(mem.file));
  assert.doesNotMatch(systemPrompt({}, mem), /Recent tasks/);
});

test("AX lines give the element's identifier, text and label", () => {
  assert.deepEqual(parseAxLine("17 button Description: 5, ID: Five"), { id: "Five", text: "5", label: "5" });
  assert.deepEqual(parseAxLine("11 button Divide"), { id: undefined, text: "Divide", label: "Divide" });
  assert.equal(parseAxLine("33 minimise button").label, "minimise button");
});

test("window pixels map to global screen points on a 2x window", () => {
  assert.deepEqual(toScreen([176, 530], { width: 460, height: 816 }, { x: -1730, y: 719, width: 230, height: 408 }), [-1642, 984]);
  assert.equal(toScreen(null, null, null), null);
});
