// Per-run agent settings, re-read from config.json at the start of every run so the app's
// Settings take effect without a restart:
//   agent.speed         fast | balanced | thorough: planner reasoning effort
//   agent.instructions  custom instructions appended to the system prompt
//   agent.memoryProvider  provider for the observer and reflector (default: the planner's)
// and the agent memory (~/.local/state/openskydive/agent-memory.json): the last runs and the
// current thread, shown to the planner as context. POST /agent/memory/reset clears it.
import { readFileSync, writeFileSync, existsSync, mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { loadConfig } from "../config.js";
import { SYSTEM_PROMPT, fastSystemPromptFor } from "./tools.js";
import { reasoningLevel, withReasoning, checkLevel, CLAUDE_EFFORTS } from "./reasoning.js";
import { memoryContext } from "./memory.js";
export { AgentMemory } from "./memory.js";

export const DECIDERS = ["auto", "mcp", "local"];
export const SPEEDS = {
  fast: { reasoning: "off", maxTurns: Infinity },
  balanced: { reasoning: "low", maxTurns: Infinity },
  thorough: { reasoning: "high", maxTurns: Infinity },
};

// Live video (Settings > Model > Live video): agent.realtime on and agent.provider a realtime provider. It runs on
// the user's own key, so it wins over a hosted model, signed in or not; the provider's name, else undefined.
export const livePlanner = (settings, providers = []) =>
  settings?.realtime === true && providers.some((x) => x.name === settings.provider && x.realtime) ? settings.provider : undefined;

export function agentSettings(rt) {
  let agent = rt.cfg.agent ?? {};
  if (rt.cfg.file) {
    try {
      const fresh = loadConfig({ ...process.env, OPENSKYDIVE_CONFIG: rt.cfg.file });
      agent = fresh.agent ?? agent;
      refreshProviders(rt, fresh);
    } catch (e) { rt.log?.(`agent: config not re-read: ${e.message}`); }
  }
  const speed = SPEEDS[agent.speed] ? agent.speed : "fast";
  const reasoningBy = agent.reasoning && typeof agent.reasoning === "object" ? agent.reasoning : {};
  return { ...agent, speed, ...SPEEDS[speed], reasoningBy, maxTurns: Infinity };
}

// Providers saved in Settings without a restart (Windows "Save", a hand edit) reach the planner: the file's
// list and default provider replace the ones read at start, and the plan's hosted models (in memory only,
// account/index.js) stay. A file that is unreadable or lists no providers (loadConfig would fall back to the
// built-in default) changes nothing. MCP grounding keeps its provider until a restart.
function refreshProviders(rt, fresh) {
  if (fresh.configError || fresh.configWarning || !Array.isArray(rt.cfg.providers) || !rt.cfg.provider) return;
  let listed = false;
  try { listed = JSON.parse(readFileSync(rt.cfg.file, "utf8").replace(/^\uFEFF/, "")).providers?.length > 0; } catch { /* unreadable */ }
  if (!listed) return;
  rt.cfg.providers = fresh.providers;
  rt.cfg.provider = fresh.provider;
}

// Persist decider settings (decider, provider, claudeModel, claudeEffort, reasoning: {provider, level}, and from the
// command bar's switches realtime, beforeLive, plannerPinned: decider.js) to config.json while preserving
// unrelated keys, and mirror them onto rt.cfg.agent so tests without a file work the same way.
export function saveAgentSettings(rt, patch = {}) {
  // The file wins when it reads: a key removed there (by hand or by the app's Settings) stays removed.
  let next = { ...(rt.cfg.agent ?? {}) };
  if (rt.cfg.file && existsSync(rt.cfg.file)) {
    try { next = { ...(JSON.parse(readFileSync(rt.cfg.file, "utf8").replace(/^\uFEFF/, "")).agent ?? {}) }; } catch { /* keep the copy in memory */ }
  }
  if (patch.decider !== undefined) {
    if (!DECIDERS.includes(patch.decider)) throw new Error(`decider must be one of ${DECIDERS.join(", ")}`);
    next.decider = patch.decider;
  }
  if (patch.provider !== undefined) {
    const name = String(patch.provider).trim();
    if (!name) delete next.provider;
    else if (!rt.cfg.providers?.some((p) => p.name === name)) throw new Error(`unknown provider "${name}"`);
    else next.provider = name;
  }
  // Live video and the pinned pick (decider.js): a false or empty value removes the key, as the app's Settings do.
  if (patch.realtime !== undefined) { if (patch.realtime) next.realtime = true; else delete next.realtime; }
  if (patch.plannerPinned !== undefined) { if (patch.plannerPinned) next.plannerPinned = true; else delete next.plannerPinned; }
  if (patch.beforeLive !== undefined) { if (patch.beforeLive) next.beforeLive = String(patch.beforeLive); else delete next.beforeLive; }
  if (patch.claudeModel !== undefined) {
    const m = String(patch.claudeModel).trim();
    if (!m) delete next.claudeModel;
    else next.claudeModel = m;
  }
  if (patch.claudeEffort !== undefined) {
    const e = String(patch.claudeEffort).trim();
    if (!e) delete next.claudeEffort;
    else if (!CLAUDE_EFFORTS.includes(e) && e !== "default") throw new Error(`claude effort must be one of ${CLAUDE_EFFORTS.join(", ")} or default`);
    else next.claudeEffort = e;
  }
  if (patch.reasoning !== undefined) {
    const { provider, level } = patch.reasoning ?? {};
    const p = rt.cfg.providers?.find((x) => x.name === provider);
    if (!p) throw new Error(`unknown provider "${provider}"`);
    next.reasoning = { ...(next.reasoning ?? {}), [p.name]: checkLevel(p, String(level ?? "").trim()) };
  }
  rt.cfg.agent = next;
  if (rt.cfg.file) {
    let root = {};
    if (existsSync(rt.cfg.file)) {
      try {
        root = JSON.parse(readFileSync(rt.cfg.file, "utf8").replace(/^\uFEFF/, ""));
      } catch (e) {
        rt.log?.(`agent: config not written (unreadable): ${e.message}`);
        return agentSettings(rt);
      }
    }
    root.agent = next;
    mkdirSync(dirname(rt.cfg.file), { recursive: true });
    writeFileSync(rt.cfg.file, JSON.stringify(root, null, 2) + "\n");
  }
  return agentSettings(rt);
}

// Provider config for the planner: the thinking level picked for this provider (agent.reasoning),
// else the speed's level where the provider speaks chat_template_kwargs.reasoning_effort (oMLX,
// vLLM, SGLang). A provider with no known way to send a level gets nothing: a hosted gateway would
// reject an unknown field (reasoning.js). Memory and intent brains pass {reasoning: "off"} only.
export function plannerConfig(p, settings) {
  const level = reasoningLevel(p, settings);
  // A provider's own default level (hosted models: low) thinks too, so it gets the same room as a pick.
  const picked = (settings.reasoningBy?.[p.name] !== undefined && level === settings.reasoningBy[p.name]) || (level !== null && level === p.reasoningDefault);
  const local = /^https?:\/\/(?:localhost|127(?:\.\d+){3}|\[::1\])(?::\d+)?(?:\/|$)/i.test(p.baseUrl ?? "");
  const tuned = settings.speed === "fast" ? { ...p, streamUsage: p.streamUsage ?? false, raceRequests: p.raceRequests ?? (local ? 2 : 3) } : p;
  return withReasoning(tuned, level, { picked });
}

// `past`: runs to show as recent tasks (an array, or an AgentMemory to read them from).
// `current`: this run's instruction. An earlier run with the same words is left out: the request
// is being made again, and that run's answer ("I have created …") would read as already done.
// `memory`: the AgentMemory, for older tasks and archived notes that match this request.
export function systemPrompt(settings, past = [], current = "", memory = null) {
  let s = settings.speed === "fast" ? fastSystemPromptFor() : SYSTEM_PROMPT;
  s += memoryContext(past, current, memory);
  if (typeof settings.instructions === "string" && settings.instructions.trim()) {
    s += `\n\nThe user's standing instructions:\n${settings.instructions.trim().slice(0, 4000)}`;
  }
  return s;
}
