// Per-run agent settings, re-read from config.json at the start of every run so the app's
// Settings take effect without a restart:
//   agent.speed         fast | balanced | thorough: planner reasoning effort and turn budget
//   agent.instructions  custom instructions appended to the system prompt
// and the agent memory (~/.local/state/openskydive/agent-memory.json): the last runs'
// instructions and answers, shown to the planner as context. POST /agent/memory/reset clears it.
import { readFileSync, writeFileSync, existsSync, rmSync } from "node:fs";
import { join } from "node:path";
import { loadConfig } from "../config.js";
import { SYSTEM_PROMPT } from "./tools.js";

export const SPEEDS = {
  fast: { reasoning: "off", maxTurns: 8 },
  balanced: { reasoning: "low", maxTurns: 12 },
  thorough: { reasoning: "high", maxTurns: 20 },
};
const MEMORY_RUNS = 8;

export function agentSettings(rt) {
  let agent = rt.cfg.agent ?? {};
  if (rt.cfg.file) {
    try { agent = loadConfig().agent ?? agent; } catch (e) { rt.log?.(`agent: config not re-read: ${e.message}`); }
  }
  const speed = SPEEDS[agent.speed] ? agent.speed : "fast";
  return { ...agent, speed, ...SPEEDS[speed], maxTurns: agent.maxTurns ?? SPEEDS[speed].maxTurns };
}

// Provider config for the planner at this speed. Reasoning is set only where the provider
// already speaks chat_template_kwargs.reasoning_effort (oMLX, vLLM, SGLang); a hosted gateway
// would reject the unknown field.
export function plannerConfig(p, settings) {
  const body = p.agentExtraBody ?? p.extraBody ?? {};
  if (body.chat_template_kwargs?.reasoning_effort === undefined) return p;
  return { ...p, agentExtraBody: { ...body, chat_template_kwargs: { ...body.chat_template_kwargs, reasoning_effort: settings.reasoning } } };
}

export class AgentMemory {
  constructor(dir) { this.file = join(dir, "agent-memory.json"); }

  load() {
    try { return existsSync(this.file) ? JSON.parse(readFileSync(this.file, "utf8")).runs ?? [] : []; } catch { return []; }
  }

  remember(run) {
    if (!run.result || run.result.state === "stopped") return;
    const runs = [...this.load(), { at: new Date().toISOString(), instruction: run.instruction, answer: run.result.text, ok: run.result.ok }].slice(-MEMORY_RUNS);
    writeFileSync(this.file, JSON.stringify({ runs }, null, 1));
  }

  reset() { rmSync(this.file, { force: true }); }
}

export function systemPrompt(settings, memory) {
  let s = SYSTEM_PROMPT;
  const past = memory.load();
  if (past.length) {
    s += `\n\nRecent tasks, newest last (context only; do not redo them unless asked):\n` +
      past.map((r) => `- "${r.instruction}" -> ${r.ok ? "" : "(not finished) "}${String(r.answer).slice(0, 200)}`).join("\n");
  }
  if (typeof settings.instructions === "string" && settings.instructions.trim()) {
    s += `\n\nThe user's standing instructions:\n${settings.instructions.trim().slice(0, 4000)}`;
  }
  return s;
}
