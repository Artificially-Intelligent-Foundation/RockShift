// The planner's tools. Each has a strict, flat schema (small local models invent step shapes
// when given a loose one) and maps to one Engine plan, so every action keeps the engine's
// background execution, local waits and step events. Invalid arguments come back to the model
// as a tool error, never reach the executor.
import { execFile } from "node:child_process";

const APP = { type: "string", description: "App bundle id (com.apple.calculator) or name (Calculator)" };
const fn = (name, description, properties, required) =>
  ({ type: "function", function: { name, description, parameters: { type: "object", properties, required } } });

export const AGENT_TOOLS = [
  fn("observe", "Read the app's accessibility tree: numbered elements with their text and values. Set screenshot true to also see the window.",
    { app: APP, screenshot: { type: "boolean" } }, ["app"]),
  fn("click", "Click one element: give element (index from observe), or description (found by vision on a screenshot), or x and y (window screenshot pixels).",
    { app: APP, element: { type: "integer" }, description: { type: "string" }, x: { type: "number" }, y: { type: "number" } }, ["app"]),
  fn("type_text", "Type text into the focused field of the app.", { app: APP, text: { type: "string" } }, ["app", "text"]),
  fn("press_key", "Press one key or chord, e.g. Return, Escape, Tab, cmd+a, ctrl+c.", { app: APP, key: { type: "string" } }, ["app", "key"]),
  fn("scroll", "Scroll an element (index) in a direction by pages.",
    { app: APP, element: { type: "integer" }, direction: { type: "string", enum: ["up", "down", "left", "right"] }, pages: { type: "number" } }, ["app", "element", "direction"]),
  fn("wait_for", "Wait until the app shows text (contains), stops showing text (gone), or a yes/no question about the screen becomes yes (question).",
    { app: APP, contains: { type: "string" }, gone: { type: "string" }, question: { type: "string" }, timeout_ms: { type: "integer" } }, ["app"]),
  fn("open_app", "Launch an app in the background (it is never brought to the front).", { app: APP }, ["app"]),
];

const str = (v) => typeof v === "string" && v.length > 0;
const num = (v) => typeof v === "number" && Number.isFinite(v);

// Tool call -> { plan } for the Engine, { observe }, { open }, or { error } for the model.
export function toPlan(name, a = {}) {
  if (!str(a.app)) return { error: "app is required" };
  const app = a.app;
  switch (name) {
    case "observe": return { observe: { app, screenshot: !!a.screenshot } };
    case "open_app": return { open: app };
    case "click": {
      const kinds = [Number.isInteger(a.element), str(a.description), num(a.x) && num(a.y)].filter(Boolean).length;
      if (kinds !== 1) return { error: "give exactly one of element, description, or x and y" };
      if (Number.isInteger(a.element)) return { plan: { app, steps: [{ click: a.element }] } };
      if (str(a.description)) return { plan: { app, steps: [{ locate_click: a.description }] } };
      return { plan: { app, steps: [{ click: [a.x, a.y] }] } };
    }
    case "type_text": return typeof a.text === "string" ? { plan: { app, steps: [{ type: a.text }] } } : { error: "text is required" };
    case "press_key": return str(a.key) ? { plan: { app, steps: [{ key: a.key }] } } : { error: "key is required" };
    case "scroll":
      if (!Number.isInteger(a.element) || !["up", "down", "left", "right"].includes(a.direction)) return { error: "element and direction are required" };
      return { plan: { app, steps: [{ scroll: { target: a.element, direction: a.direction, pages: num(a.pages) ? a.pages : 1 } }] } };
    case "wait_for": {
      const conds = [str(a.contains) && { ax_contains: a.contains }, str(a.gone) && { ax_absent: a.gone }, str(a.question) && { vision: a.question }].filter(Boolean);
      if (conds.length !== 1) return { error: "give exactly one of contains, gone, or question" };
      return { plan: { app, steps: [], until: conds[0], timeout_ms: Math.min(num(a.timeout_ms) ? a.timeout_ms : 5000, 30000) } };
    }
    default: return { error: `unknown tool ${name}` };
  }
}

// Launch in the background: `open -g` never activates the app.
export function openApp(app) {
  const args = /^[\w-]+(\.[\w-]+)+$/.test(app) && !app.endsWith(".app") ? ["-g", "-b", app] : ["-g", "-a", app];
  return new Promise((ok, fail) => execFile("open", args, { timeout: 15000 }, (e) => (e ? fail(new Error(`open ${app}: ${e.message}`)) : ok())));
}

export const SYSTEM_PROMPT = `You operate macOS apps for the user, in the background, through tools.
Every action runs without moving the user's pointer or changing the front app.

How to work:
1. Start with observe on the app unless you already know its elements.
2. Prefer the keyboard: type_text enters numbers, words and whole expressions at once (in Calculator, type_text "144/12=" computes it). Click only what the keyboard cannot reach.
   Typing adds to what is already there, so clear first when you enter a new value: Escape in Calculator, cmd+a in a text field to replace it.
3. To click, use the element index exactly as observe printed it, after checking its label; use description only when the tree has no suitable element.
4. Call every tool you already know you need in the same turn; they run in order, each as soon as you finish writing it.
5. A tool result that starts with "ok" means the action happened exactly once, completely (every typed character and key was delivered). Never repeat it to make sure: repeating keys such as = or Return changes the result. Read the outcome from the "Changed on screen" lines and the app state in the last result of each turn; a result field showing a value is the answer, even when it shows no "=" sign. Use wait_for when something takes time.
6. Text you write is not an action. Never say you did something unless a tool result shows it.
7. When the task is done, or cannot be done, answer in one or two short sentences with no tool call. Report values you read (for example a calculator result) exactly as the app shows them.
8. If the user sends a new message while you work, it replaces or corrects the task: follow the newest message.`;
