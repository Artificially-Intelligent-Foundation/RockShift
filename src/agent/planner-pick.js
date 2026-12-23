// Select a user-configured planner, with a streaming provider taking precedence when enabled.
import { isCloud } from "../legacy-provider.js";
import { DEFAULT_PROVIDER } from "../config.js";
import { livePlanner } from "./settings.js";

// The built-in local preset exactly as shipped (name, server and model), which the apps write into a fresh
// config: being there is not a choice. Any edit to it makes it the user's own.
export const isPreset = (p) => !!p && p.name === DEFAULT_PROVIDER.name && p.baseUrl === DEFAULT_PROVIDER.baseUrl && p.model === DEFAULT_PROVIDER.model;

// The planner the user set up themselves (step 3), or undefined.
export function ownPlanner(cfg, settings = {}, reach) {
  const known = (n) => n && !isCloud(n) && cfg.providers?.some((x) => x.name === n && !x.realtime) ? n : undefined;
  const picked = known(settings.provider) ?? known(cfg.agent?.provider);
  if (picked) return picked;
  const p = cfg.provider;
  if (!p || isCloud(p.name) || p.realtime) return undefined;
  if (!isPreset(p) || cfg.explicitProvider) return p.name;
  reach?.refresh?.(p);
  return reach?.known?.(p) === true ? p.name : undefined;
}

export function plannerName(rt, settings = {}, reach) {
  const { cfg } = rt;
  return livePlanner(settings, cfg.providers) ?? ownPlanner(cfg, settings, reach) ?? cfg.provider.name;
}
