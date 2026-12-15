// Plan engine: one request runs a whole intent (clicks, typing, vision clicks, waits) on the
// local machine, so an agent spends one model turn per intent instead of one per action.
// Waits poll locally (AX text, frame hash, or the vision model), never through the agent.
// Optional hooks: `signal` (AbortSignal) stops a plan between steps and inside waits, and
// `onStep({app, action, point, size, label})` fires just before each action runs, with the
// target in frame pixels when the step has one (the HUD's cursor companion moves there).
const q = (v) => JSON.stringify(v);

function sleep(ms, signal) {
  return new Promise((ok, fail) => {
    if (signal?.aborted) return fail(signal.reason ?? new Error("aborted"));
    const t = setTimeout(() => { signal?.removeEventListener("abort", stop); ok(); }, ms);
    const stop = () => { clearTimeout(t); fail(signal.reason ?? new Error("aborted")); };
    signal?.addEventListener("abort", stop, { once: true });
  });
}

function checkAbort(signal) {
  if (signal?.aborted) throw signal.reason instanceof Error ? signal.reason : new Error(String(signal.reason ?? "aborted"));
}

export class Engine {
  constructor(executor, vision, { pollMs = 250 } = {}) {
    this.x = executor;
    this.vision = vision;
    this.pollMs = pollMs;
  }

  async act(app, step, located, hooks = {}) {
    const on = (action, point, size, label) => hooks.onStep?.({ app, action, point, size, label });
    if ("click" in step) {
      const t = step.click;
      await on("click", Array.isArray(t) ? t : null, Array.isArray(t) ? this.x.lastSize?.(app) : null, Array.isArray(t) ? undefined : `element ${t}`);
      await this.x.click(app, t);
      return "clicked";
    }
    if ("type" in step) { await on("type", null, null, step.type); await this.x.type(app, step.type); return "typed"; }
    if ("key" in step) { await on("key", null, null, step.key); await this.x.key(app, step.key); return "pressed"; }
    if ("scroll" in step) {
      const { target, direction, pages } = step.scroll;
      await on("scroll", Array.isArray(target) ? target : null, null, direction);
      await this.x.scroll(app, target, direction, pages);
      return "scrolled";
    }
    if ("drag" in step) {
      const { from, to } = step.drag;
      await on("drag", from, this.x.lastSize?.(app), "drag");
      await this.x.drag(app, from, to);
      return "dragged";
    }
    if ("strokes" in step) {
      const lines = step.strokes.filter((l) => Array.isArray(l) && l.length > 1);
      await on("drag", lines[0]?.[0] ?? null, this.x.lastSize?.(app), `${lines.length} stroke(s)`);
      return `drew ${await this.x.strokes(app, lines)} segment(s)`;
    }
    if ("locate_click" in step) {
      const r = located ?? (await this.vision.locate(await this.x.frame(app), step.locate_click));
      if (!r.point) throw new Error(`vision could not place "${step.locate_click}" (${r.raw})`);
      checkAbort(hooks.signal);
      await on("click", r.point, r.size, step.locate_click);
      await this.x.click(app, r.point);
      return `clicked ${q(r.point)} from vision in ${r.ms} ms${r.aborted ? " (stream stopped early)" : ""}`;
    }
    throw new Error(`unknown step ${q(step)}`);
  }

  async until(app, cond, baseline, timeoutMs, signal) {
    const end = Date.now() + timeoutMs;
    let polls = 0;
    let last = "";
    for (;;) {
      checkAbort(signal);
      polls++;
      if ("ax_contains" in cond || "ax_absent" in cond) {
        const s = await this.x.ax(app);
        if ("ax_contains" in cond ? s.includes(cond.ax_contains) : !s.includes(cond.ax_absent)) return `held after ${polls} poll(s)`;
      } else if (cond.screen_changed) {
        if ((await this.x.hash(app)) !== baseline) return `screen changed after ${polls} poll(s)`;
      } else if ("vision" in cond) {
        const r = await this.vision.check(await this.x.frame(app), cond.vision);
        last = r.raw;
        if (r.yes) return `vision yes after ${polls} poll(s)`;
      } else {
        throw new Error(`unknown condition ${q(cond)}`);
      }
      if (Date.now() >= end) throw new Error(`condition ${q(cond)} not met in ${timeoutMs} ms (${polls} polls)${last ? `; vision said: ${last}` : ""}`);
      await sleep(this.pollMs, signal);
    }
  }

  // With static_layout, consecutive locate_click steps are grounded on one frame: in one model
  // call when the vision provider supports it, otherwise in parallel.
  async prelocate(app, steps, i) {
    let j = i;
    while (j < steps.length && "locate_click" in steps[j]) j++;
    if (j - i < 2) return [];
    return this.vision.locateMany(await this.x.frame(app), steps.slice(i, j).map((s) => s.locate_click));
  }

  async plan({ app, steps = [], until, timeout_ms = 8000, screenshot = false, static_layout = false }, hooks = {}) {
    const t0 = Date.now();
    const all = [...steps, ...(until ? [{ wait: until }] : [])];
    const needHash = all.some((s) => s.wait?.screen_changed);
    const events = [];
    let baseline = null;
    let failed = null;
    let pre = [];
    for (const [i, step] of all.entries()) {
      const s0 = Date.now();
      try {
        checkAbort(hooks.signal);
        let note;
        if (step.wait) {
          note = await this.until(app, step.wait, baseline, step.timeout_ms ?? timeout_ms, hooks.signal);
        } else {
          if (needHash) baseline = await this.x.hash(app);
          if (static_layout && "locate_click" in step && pre.length === 0) pre = await this.prelocate(app, all, i);
          note = await this.act(app, step, "locate_click" in step ? pre.shift() : undefined, hooks);
        }
        events.push({ i, step: q(step).slice(0, 120), ms: Date.now() - s0, note });
      } catch (e) {
        failed = { i, step, error: e.message, aborted: !!hooks.signal?.aborted };
        events.push({ i, step: q(step).slice(0, 120), ms: Date.now() - s0, note: `FAILED: ${e.message}` });
        break;
      }
    }
    const state = await this.x.ax(app).catch((e) => `AX state unavailable: ${e.message}`);
    const image = screenshot || (failed && !failed.aborted) ? await this.x.frame(app).catch(() => null) : null;
    return { ok: !failed, failed, total_ms: Date.now() - t0, events, state: state.slice(0, 6000), image };
  }
}
