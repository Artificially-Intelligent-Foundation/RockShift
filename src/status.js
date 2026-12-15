// What /health reports about the two models in play, for the command bar's status capsules:
//   mcp    the vision model behind the MCP tools (observe, act), the last MCP client that connected,
//          and its token quota and use (vision/meter.js).
//   agent  the built-in agent's planner: a local model, a hosted chat model, or a streaming
//          (realtime) model.
import { agentSettings } from "./agent/settings.js";

const LOOPBACK = /^https?:\/\/(127\.\d+\.\d+\.\d+|localhost|\[::1\])(:\d+)?(\/|$)/i;

export const isLocal = (p) => !p.realtime && LOOPBACK.test(p.baseUrl ?? "");

// Last client that sent an MCP initialize, from the body of an /mcp request.
export function noteClient(state, body) {
  const msgs = Array.isArray(body) ? body : body ? [body] : [];
  const info = msgs.find((m) => m?.method === "initialize")?.params?.clientInfo;
  if (info?.name) state.lastClient = { name: String(info.name).slice(0, 60), at: new Date().toISOString() };
}

export function modelStatus(rt, state = {}) {
  const p = rt.cfg.provider;
  const meter = rt.engine?.vision?.provider?.meter;
  const mcp = { provider: p.name, model: p.model, local: isLocal(p), client: state.lastClient ?? null,
    tokens: meter ? meter.snapshot(isLocal(p)) : { used: null, quota: { kind: isLocal(p) ? "unlimited" : "unknown" } } };
  let wanted = rt.cfg.agent?.provider ?? p.name;
  try { wanted = agentSettings(rt).provider ?? wanted; } catch { /* keep the startup config */ }
  const a = rt.cfg.providers?.find((x) => x.name === wanted) ?? p;
  const kind = a.realtime ? "streaming" : isLocal(a) ? "local" : "hosted";
  return { mcp, agent: { provider: a.name, model: a.model, kind } };
}
