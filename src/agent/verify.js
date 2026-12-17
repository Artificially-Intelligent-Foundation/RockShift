// The check before "done": a planner may not end a run on an answer while an app it changed has
// not been looked at again since. The tool result of an action carries the app state, but a model
// that expects success reads it as success (a click above the Dark thumbnail answered "Dark Mode
// has been turned on" while the result said nothing changed). So when the model answers while an
// app it acted on is unobserved, the run asks it once more to observe that app with a screenshot
// and compare it with every part of the request, and to answer only from what it sees.
// observe and wait_for on an app count as looking at it; the gate asks at most MAX_ASKS times a run.

const CHANGES = new Set(["click", "type_text", "press_key", "scroll", "draw"]);
const CHECKS = new Set(["observe", "wait_for"]);
export const MAX_ASKS = 2;

const ok = (text) => !/^(error|failed|cancelled)/.test(text ?? "");
const appOf = (call) => { try { return JSON.parse(call.function.arguments || "{}").app ?? null; } catch { return null; } };

export class Verifier {
  constructor({ enabled = true } = {}) {
    this.enabled = enabled;
    this.unchecked = new Map(); // lowercased app -> the name the model used
    this.asks = 0;
  }

  // One turn's results ({call, text}), in the order they ran.
  note(results) {
    for (const r of results) {
      const name = r.call.function.name;
      const app = appOf(r.call);
      if (!app) continue;
      if (CHANGES.has(name)) this.unchecked.set(app.toLowerCase(), app);
      else if (CHECKS.has(name) && ok(r.text)) this.unchecked.delete(app.toLowerCase());
    }
  }

  // The message that sends the model back to check, or null when its answer may stand.
  // tools: the tools of this run; without observe there is nothing to check with.
  ask(tools = []) {
    if (!this.enabled || !this.unchecked.size || this.asks >= MAX_ASKS) return null;
    if (!tools.some((t) => t.function?.name === "observe")) return null;
    this.asks++;
    const apps = [...this.unchecked.values()].map((a) => `"${a}"`).join(", ");
    return `Before you answer, check the result yourself: you changed ${apps} and have not looked at it since. ` +
      `Call observe with screenshot true on ${this.unchecked.size > 1 ? "each of them" : "it"} (and on any other app the request names), ` +
      `then compare what you see with every part of the user's request. Say the task is done only if that observation shows it; ` +
      `if it does not, keep working, or say plainly what is not done.`;
  }
}
