// One agent run: plan with a streaming brain, execute each tool call as soon as it is complete,
// feed results back, repeat until the model answers without a tool call. Interrupts:
//   steer(text)  aborts the model stream and the running step, then replans with the new message
//   stop()       aborts and ends the run
// Every action goes through Runtime.run, so runs and MCP clients share one queue and every
// request ends with the executor's reset().
import { SYSTEM_PROMPT, toPlan, openApp, toolsFor, wantsFront } from "./tools.js";
import { toScreen } from "../executor/window.js";
import { parseAxLine } from "../executor/axframe.js";
import { imageSize } from "../vision/grounding.js";

const STATE_CHARS = 4000;
const KEEP = { reset: false };

export class AgentRun {
  constructor({ id, instruction, brain, rt, emit, maxTurns = 12, system = SYSTEM_PROMPT }) {
    Object.assign(this, { id, instruction, brain, rt, maxTurns, system });
    this.emit = (e) => emit({ ...e, run_id: id, t: Date.now() });
    this.inbox = [];
    this.stopped = false;
    this.ctl = null;
    this.seen = new Map(); // app -> last AX state shown to the model
    this.latest = new Map(); // app -> newest AX state read, for naming element targets
    this.stats = { turns: 0, tool_calls: 0, model_ms: 0, started: Date.now() };
  }

  start() {
    this.done = this.loop().catch((e) => this.finish(false, `Error: ${e.message}`, "error", e.message));
    return this.done;
  }

  steer(text) {
    this.inbox.push(text);
    this.emit({ type: "status", state: "planning", message: "steered" });
    this.ctl?.abort(new Error("steered"));
  }

  stop() {
    this.stopped = true;
    this.ctl?.abort(new Error("stopped"));
  }

  status(state, message) { this.emit({ type: "status", state, ...(message && { message }) }); }

  finish(ok, text, state = ok ? "done" : "error", message) {
    if (this.result) return this.result;
    this.brain.close?.(); // a realtime brain holds a session per run
    const ms = Date.now() - this.stats.started;
    this.result = { ok, text, state, ...this.stats, ms };
    this.emit({ type: "final", ok, text, turns: this.stats.turns, tool_calls: this.stats.tool_calls, ms });
    this.status(state, message);
    return this.result;
  }

  async loop() {
    const messages = (this.messages = [{ role: "system", content: this.system }, { role: "user", content: this.instruction }]);
    this.status("planning");
    for (let turn = 1; turn <= this.maxTurns; turn++) {
      if (this.stopped) return this.finish(false, "Stopped.", "stopped");
      while (this.inbox.length) messages.push({ role: "user", content: this.inbox.shift() });
      this.ctl = new AbortController();
      const signal = this.ctl.signal;
      if (turn > 1) this.status("planning", `turn ${turn}`);
      const execs = [];
      let chain = Promise.resolve();
      let r = null;
      let err = null;
      try {
        r = await this.brain.turn({
          messages, tools: toolsFor(messages), signal,
          onText: (delta) => this.emit({ type: "text", delta }),
          onRetry: (r) => this.status("planning", `model busy (HTTP ${r.status}), retrying in ${Math.round(r.wait_ms / 1000)} s`),
          onToolCall: (call) => { const p = (chain = chain.then(() => this.exec(call, signal))); execs.push(p); },
        });
      } catch (e) { err = e; }
      const results = await Promise.all(execs);
      if (results.length) await this.rt.run(async () => {}); // one reset per turn, through the queue
      this.stats.turns++;
      this.stats.tool_calls += results.length;
      if (r) this.stats.model_ms += r.ms;
      this.emit({ type: "turn", n: turn, ms: r?.ms ?? null, first_token_ms: r?.firstTokenMs ?? null, tool_calls: results.map((x) => x.call.function.name), interrupted: signal.aborted });
      if (err && !signal.aborted) throw err;
      if (results.length) record(messages, r?.text ?? "", results, this.seen);
      if (signal.aborted) continue;
      if (!results.length && !r.text && !this.nudged) {
        // An empty reply is neither an action nor an answer: ask once more.
        this.nudged = true;
        messages.push({ role: "user", content: "You replied with nothing. Call the next tool, or answer if the task is done." });
        continue;
      }
      if (!results.length) return this.finish(!!r.text, r.text || "The model gave no answer.");
    }
    return this.finish(false, `No answer after ${this.maxTurns} model turns.`);
  }

  // Run one tool call; never throws (errors go back to the model as the tool result).
  async exec(call, signal) {
    const name = call.function.name;
    if (signal.aborted) return { call, text: "cancelled: the user interrupted before this ran" };
    let args;
    try { args = JSON.parse(call.function.arguments || "{}"); } catch { return { call, text: "error: arguments are not valid JSON" }; }
    const p = name === "activate_app" && !wantsFront(this.messages)
      ? { error: "the user did not ask to bring an app to the front; operate it in the background" }
      : toPlan(name, args);
    this.emit({ type: "tool", name, args, state: "started" });
    this.status("acting", name);
    const t0 = Date.now();
    let out;
    try {
      if (p.error) out = { text: `error: ${p.error}` };
      else if (p.open) {
        await openApp(p.open, { front: p.front });
        out = { text: p.front ? `ok: ${p.open} is now the front app` : `ok: ${p.open} is running in the background` };
      }
      else if (p.observe) out = await this.rt.run(() => this.observe(p.observe), KEEP);
      else out = await this.rt.run(() => this.plan(p.plan, signal), KEEP);
    } catch (e) {
      out = { text: `error: ${e.message}` };
    }
    if (out.state) this.latest.set(out.app, out.state);
    const ok = !out.text.startsWith("error") && !out.text.startsWith("failed");
    this.emit({ type: "tool", name, state: ok ? "done" : "failed", ms: Date.now() - t0, note: out.text.slice(0, 300) });
    return { call, ...out };
  }

  async observe({ app, screenshot }) {
    const x = this.rt.engine.x;
    const state = await x.ax(app);
    return { app, text: `ok: state of ${app} follows`, state, image: screenshot ? await x.frame(app) : null };
  }

  async plan(plan, signal) {
    const res = await this.rt.engine.plan(plan, { signal, onStep: (s) => this.onStep(s) });
    const notes = res.events.map((e) => e.note).join("; ");
    const text = res.ok ? `ok: ${notes} (${res.total_ms} ms)` : `failed: ${res.failed.error}`;
    return { app: plan.app, text, state: res.state, image: res.image };
  }

  // Step event for the HUD, with the target in global screen points: a pixel target is converted
  // through the window frame; an element target is named from the AX line the model saw and
  // placed at the element's own centre when the Accessibility API can reach it.
  async onStep({ app, action, point, size, label }) {
    const x = this.rt.engine.x;
    const idx = /^element (\d+)$/.exec(label ?? "")?.[1];
    const line = idx && new RegExp(`^\\s*${idx} (.*)$`, "m").exec(this.latest.get(app) ?? "")?.[1];
    const el = line ? parseAxLine(line) : null;
    const [frame, centre] = await Promise.all([
      x.windowFrame?.(app).catch(() => null),
      el ? x.elementCentre?.(app, el).catch(() => null) : null,
    ]);
    if (el) label = el.label;
    let sz = size ?? (point ? x.lastSize?.(app) : null);
    if (point && !sz) sz = await x.frame(app).then(() => x.lastSize(app)).catch(() => null);
    const screen = centre?.point ?? toScreen(point, sz, frame);
    this.emit({ type: "step", app, action, ...(screen && { point: screen, x: screen[0], y: screen[1] }), ...(label && { label }),
      ...(frame && { window_frame: { x: frame.x, y: frame.y, width: frame.width, height: frame.height } }) });
  }
}

// Lines of the AX state without element indices, so a renumbered tree does not count as change.
const lines = (s) => s.split("\n").map((l) => l.replace(/^\s*\d+ /, "").trim()).filter(Boolean);

// What changed since the model last saw this app: small models act on a short list of changed
// lines far more reliably than on two full trees.
function changes(before, after) {
  if (!before) return "";
  const old = new Set(lines(before));
  const fresh = lines(after).filter((l) => !old.has(l));
  return fresh.length ? `\nChanged on screen since you last looked:\n${fresh.slice(0, 15).map((l) => `  ${l}`).join("\n")}` : "\nNo visible change since you last looked.";
}

// Append the assistant turn and its tool results; the app state rides on the last result only.
function record(messages, text, results, seen) {
  messages.push({ role: "assistant", content: text, tool_calls: results.map((x) => x.call) });
  const last = results.length - 1;
  results.forEach((x, k) => {
    let extra = "";
    if (k === last && x.state) {
      extra = `${changes(seen.get(x.app), x.state)}\n\nApp state now:\n${x.state.slice(0, STATE_CHARS)}`;
      seen.set(x.app, x.state);
    }
    messages.push({ role: "tool", tool_call_id: x.call.id, content: x.text + extra });
  });
  const images = results.filter((x) => x.image).map((x) => ({ type: "image_url", image_url: { url: `data:${imageSize(x.image)?.mime ?? "image/jpeg"};base64,${x.image.toString("base64")}` } }));
  if (images.length) messages.push({ role: "user", content: [...images, { type: "text", text: "Screenshot of the window from the tool results above." }] });
}
