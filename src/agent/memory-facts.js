// Key details from one run: the sites and files opened, searches, text typed and menus chosen.
// Repeated clicks, scrolls, keys and observations are left out; the memory keeps only these facts.
import { meta } from "./projection.js";

const READ_ONLY = new Set(["observe", "wait_for", "product_docs"]);
export const clip = (s, n) => {
  const t = String(s ?? "").replace(/\s+/g, " ").trim();
  return t.length > n ? `${t.slice(0, n - 1)}…` : t;
};
const resultLine = (text) => clip(String(text ?? "").split("\n")[0].replace(/^(ok|failed|error)\s*:?\s*/i, ""), 110);

export function summarizeAction(name, args = {}) {
  const app = args?.app ? String(args.app) : "";
  if (name === "open_app") {
    const bits = [app, args.url && `url=${args.url}`, args.search && `search="${clip(args.search, 60)}"`, args.file && `file=${args.file}`].filter(Boolean);
    return clip(`open_app ${bits.join(" ")}`, 180);
  }
  if (name === "act" && Array.isArray(args.steps)) {
    const steps = args.steps.slice(0, 4).map((s) => [
      s?.action, s?.element !== undefined && `#${s.element}`, s?.ref, s?.text && `"${clip(s.text, 40)}"`,
      s?.url && `url=${s.url}`, s?.search && `search="${clip(s.search, 40)}"`,
    ].filter(Boolean).join(" ")).join(", ");
    return clip(`act ${app} ${steps}${args.steps.length > 4 ? ", …" : ""}`.trim(), 180);
  }
  const bits = [];
  for (const k of ["element", "description", "text", "key", "option", "url", "search", "file", "direction", "pages"]) {
    const v = args?.[k];
    if (v === undefined || v === null || v === "") continue;
    bits.push(k === "text" || k === "description" ? `"${clip(v, 60)}"` : String(v));
  }
  if (!bits.length && args && Object.keys(args).length) bits.push(clip(JSON.stringify(args), 100));
  return clip(`${name}${app ? ` ${app}` : ""}${bits.length ? ` ${bits.join(" ")}` : ""}`, 180);
}

function actionFacts(name, args, result, app) {
  const out = [];
  if (name === "open_app") {
    if (args.url) out.push(`Visited ${args.url}${app ? ` in ${app}` : ""}${result ? ` — ${result}` : ""}`);
    else if (args.search) out.push(`Searched "${clip(args.search, 60)}"${app ? ` in ${app}` : ""}${result ? ` — ${result}` : ""}`);
    else if (args.file) out.push(`Opened ${args.file}${app ? ` in ${app}` : ""}`);
    else if (app) out.push(`Opened ${app}`);
    return out;
  }
  if (name === "type_text" && args.text) return [`Typed "${clip(args.text, 90)}"${app ? ` in ${app}` : ""}`];
  if (name === "select_menu" && args.menu && args.item) return [`Selected ${args.menu} > ${args.item}${app ? ` in ${app}` : ""}`];
  if (name === "act" && Array.isArray(args.steps)) {
    for (const step of args.steps.slice(0, 4)) {
      if (!step || typeof step !== "object") continue;
      if (step.text && ["type", "type_text", "write", "set", "fill"].includes(step.action)) out.push(`Typed "${clip(step.text, 90)}"${app ? ` in ${app}` : ""}`);
      else if (step.url) out.push(`Visited ${step.url}${app ? ` in ${app}` : ""}`);
      else if (step.search) out.push(`Searched "${clip(step.search, 60)}"${app ? ` in ${app}` : ""}`);
    }
    return out;
  }
  // Other tools (click, drag, scroll, press_key, wait_for, quit_app) are noise for memory.
  return out;
}

/** { facts, apps } for one run, read from its thread log entries tagged with the run id. */
export function factsOf(run) {
  const log = run?.thread?.log;
  const facts = [];
  const apps = new Set(run?.appsUsed ?? []);
  if (Array.isArray(log)) {
    const results = new Map();
    for (const m of log) {
      const k = meta(m);
      if (k.run !== run.id || m.role !== "tool" || !m.tool_call_id) continue;
      results.set(m.tool_call_id, String(m.content ?? ""));
    }
    for (const m of log) {
      const k = meta(m);
      if (k.run !== run.id || m.role !== "assistant") continue;
      for (const c of m.tool_calls ?? []) {
        const name = c?.function?.name;
        if (!name || READ_ONLY.has(name)) continue;
        let args = {};
        try { args = JSON.parse(c.function.arguments || "{}"); } catch { /* keep empty args */ }
        const app = String(args?.app ?? "");
        if (app) apps.add(app);
        const res = results.get(c.id) ?? "";
        const lines = actionFacts(name, args, resultLine(res), app);
        if (!lines.length && !["click", "drag", "scroll", "press_key", "wait_for", "quit_app", "draw", "activate_app", "open_settings", "resize_bar", "change_settings"].includes(name)) {
          lines.push(summarizeAction(name, args));
        }
        for (const line of lines) if (line && !facts.includes(line)) facts.push(line);
      }
    }
  }
  return { facts: facts.slice(0, 8), apps: [...apps] };
}

/** Key details of a stored run (legacy entries with raw actions are reduced to their summaries). */
export function detailsOf(r) {
  if (Array.isArray(r?.facts)) return r.facts;
  return (Array.isArray(r?.actions) ? r.actions : []).map((a) => `${a?.summary ?? ""}${a?.ok === false ? " (failed)" : ""}`).filter(Boolean);
}
