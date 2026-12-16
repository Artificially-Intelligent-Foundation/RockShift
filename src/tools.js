// MCP surface shared by the stdio entry and the HTTP app: `observe` and `act`.
// One Runtime serves every connected agent; requests are serialized (one UI at a time) and each
// ends by dropping app bindings, so no capture stream outlives a request.
import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { ListToolsRequestSchema, CallToolRequestSchema } from "@modelcontextprotocol/sdk/types.js";
import { appendFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { loadConfig } from "./config.js";
import { createExecutor } from "./executor/native/backend.js";
import { Vision } from "./vision/index.js";
import { Engine } from "./engine.js";
import { imageSize } from "./vision/grounding.js";
import { agentName, resolveStep } from "./step.js";
import { observeApp } from "./screentext.js";

export const VERSION = "0.1.0";

const COND = {
  type: "object",
  description: "One of {ax_contains: text} | {ax_absent: text} | {screen_changed: true} | {vision: yes/no question}",
  properties: { ax_contains: { type: "string" }, ax_absent: { type: "string" }, screen_changed: { type: "boolean" }, vision: { type: "string" } },
};
const APP = { type: "string", description: "Bundle id, app name or .app path" };
const MAX_WIDTH = { type: "number", description: "Cap the screenshot's width in pixels (e.g. 1280): a smaller image returns faster; click coordinates are then in that image's pixels" };
const STATE = { type: "string", description: "AX tree returned after the plan: \"full\" (default), \"none\", or \"a|b\" for only the lines containing a or b" };

export const TOOLS = [
  {
    name: "observe",
    description: "Return an app's full accessibility tree (element indices usable by act), optionally with a screenshot. " +
      "When the tree has no content (WeChat, canvases, games) it adds the window's text, recognized on the Mac, " +
      "with each line's pixel for act {click: [x, y]}; ocr forces it on or off. A hidden app or closed main window is " +
      "reopened in the background. Background only: focus and pointer never move.",
    inputSchema: { type: "object", required: ["app"], properties: { app: APP, screenshot: { type: "boolean" }, ocr: { type: "boolean" }, max_width: MAX_WIDTH } },
  },
  {
    name: "act",
    description: "Run a whole UI plan in one call, in the background (except draw). steps run in order; each is one of " +
      "{click: elementIndex | [x, y], hold_ms?, modifiers?} (hold_ms: how long the button stays down, default 22; modifiers: ['cmd'|'shift'|'alt'|'ctrl'] held during the press. Coordinate clicks and drags in Device Hub (a streamed physical iPhone) carry cmd unless modifiers is given; [] sends a plain click), {type: text}, {key: xdotool key}, {scroll: {target, direction, pages}}, " +
      "{drag: {from: [x, y], to: [x, y]}, modifiers?}, {strokes: [[[x, y], ...], ...]} (polylines; background drags do not draw on PencilKit canvases such as Notes Markup), " +
      "{draw: [[[x, y], ...], ...]} (polylines drawn with the real mouse, which does draw on PencilKit canvases: the app comes to the front while drawing, then the pointer and the previous front app come back; only when the user asked to draw), " +
      "{locate_click: description} (the configured vision model finds and clicks it; verify with a wait), " +
      "{shift: {target, by, px_per_unit | pt_per_unit, readout?, toggle?, axis?, tolerance?}} (move the element whose AX text is target by `by` units, e.g. a timeline clip by seconds, " +
      "in a closed loop: drag, read where it went, correct; readout is the AX text of a timecode that changes with the move and is then the truth; toggle is the AX text of a switch clicked before and after, e.g. snapping; " +
      "px_per_unit is in the last screenshot's pixels; the measured scale is kept for the next shift of that element), " +
      "or {wait: condition, timeout_ms?}. `until` is a final condition; waits poll locally. " +
      "static_layout: true grounds consecutive locate_click steps in parallel on one frame. " +
      "WeChat logs the account out on synthesized keyboard input, so a WeChat plan with type or key is refused before any step runs; clicks and scrolls work there. " +
      "Returns per-step timings, the AX tree after the plan (see state), and a screenshot when asked or on failure.",
    inputSchema: {
      type: "object", required: ["app", "steps"],
      properties: {
        app: APP, steps: { type: "array", items: { type: "object" } }, until: COND,
        timeout_ms: { type: "number" }, screenshot: { type: "boolean" }, static_layout: { type: "boolean" }, state: STATE, max_width: MAX_WIDTH,
      },
    },
  },
];

export class Runtime {
  constructor(cfg = loadConfig()) {
    this.cfg = cfg;
    mkdirSync(cfg.logDir, { recursive: true });
    this.log = (m) => appendFileSync(join(cfg.logDir, "openskydive.log"), `${new Date().toISOString()} ${process.pid} ${m}\n`);
    this.executor = createExecutor(cfg.executor, this.log);
    this.engine = new Engine(this.executor, new Vision(cfg.provider), { pollMs: cfg.pollMs });
    this.queue = Promise.resolve();
    this.latest = new Map(); // app -> newest AX text, for naming element targets in MCP step events
    this.onStep = null; // optional sink wired by RunManager to publish direct MCP steps to /events
  }

  // Serialize requests from all agents and drop bindings afterwards. The built-in agent passes
  // reset: false for the tool calls inside one model turn and resets once when the turn ends.
  run(fn, { reset = true } = {}) {
    const next = this.queue.then(fn).finally(() => (reset ? this.executor.reset() : undefined));
    this.queue = next.catch(() => {});
    return next;
  }

  // hooks ({signal, onStep}) reach the plan engine: delegated runs (agent/delegate.js) use them
  // to interrupt an act and to show its steps on the HUD.
  async call(name, args = {}, client = "unknown", hooks = {}) {
    const t0 = Date.now();
    try {
      const result = await this.run(async () => {
        if (name === "observe") {
          const { ax, text, png } = await observeApp(this.engine.x, args);
          if (args.app && ax) this.latest.set(args.app, ax);
          const content = [{ type: "text", text }];
          if (png) content.push(image(png));
          return { content };
        }
        if (name === "act") {
          const effective = hooks.onStep || !this.onStep ? hooks : {
            ...hooks,
            onStep: async (s) => {
              const ev = await resolveStep(this.engine.x, this.latest.get(s.app), s);
              this.onStep({ ...ev, source: "mcp", agent: agentName(client), agent_id: `mcp:${client}`, t: Date.now() });
            },
          };
          const { image: img, ...rest } = await this.engine.plan(args, effective);
          if (args.app && rest.state && (!args.state || args.state === "full")) this.latest.set(args.app, rest.state);
          const shift = rest.ok && args.steps?.findLast?.((s) => s && "shift" in s);
          if (shift) this.lastShift = { app: args.app, step: shift, at: Date.now(), client };
          const content = [{ type: "text", text: JSON.stringify(rest, null, 1) }];
          if (img) content.push(image(img));
          return { content, isError: !rest.ok };
        }
        throw new Error(`unknown tool ${name}`);
      });
      this.log(`${client} ${name} ${args.app} ok=${!result.isError} ${Date.now() - t0}ms`);
      return result;
    } catch (e) {
      this.log(`${client} ${name} error ${e.message}`);
      return { content: [{ type: "text", text: `openskydive ${name} failed: ${e.message}` }], isError: true };
    }
  }

  // A fresh MCP Server bound to this runtime (one per stdio process or HTTP request).
  // `clientHint` carries the HTTP client name recovered from mcp-session-id, header or User-Agent.
  server(clientHint) {
    const s = new Server({ name: "openskydive", version: VERSION }, { capabilities: { tools: {} } });
    s.setRequestHandler(ListToolsRequestSchema, async () => ({ tools: TOOLS }));
    s.setRequestHandler(CallToolRequestSchema, async (req) => {
      const client = s.getClientVersion()?.name ?? clientHint ?? "unknown";
      return this.call(req.params.name, req.params.arguments, client);
    });
    return s;
  }
}

function image(buf) {
  return { type: "image", data: buf.toString("base64"), mimeType: imageSize(buf)?.mime ?? "image/jpeg" };
}
