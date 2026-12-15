// Agent runs for the HUD: one active run at a time (one UI), an event log that late SSE
// subscribers can replay (Last-Event-ID), and brain selection per run.
import { randomUUID } from "node:crypto";
import { AgentRun } from "./loop.js";
import { ChatBrain } from "./chat.js";
import { RealtimeBrain } from "./realtime.js";
import { agentSettings, plannerConfig, systemPrompt, AgentMemory } from "./settings.js";

const KEEP_EVENTS = 2000;

export class RunManager {
  constructor(rt) {
    this.rt = rt;
    this.events = [];
    this.seq = 0;
    this.subs = new Set();
    this.runs = new Map();
    this.active = null;
    this.memory = new AgentMemory(rt.cfg.logDir);
  }

  publish(e) {
    const ev = { seq: ++this.seq, ...e };
    this.events.push(ev);
    if (this.events.length > KEEP_EVENTS) this.events.splice(0, this.events.length - KEEP_EVENTS);
    for (const s of this.subs) s(ev);
    this.rt.log?.(`agent ${e.run_id} ${e.type}${e.state ? ` ${e.state}` : ""}${e.name ? ` ${e.name}` : ""}`);
  }

  // Events after seq `after` (all kept events when undefined), then live ones until unsubscribed.
  subscribe(fn, after) {
    for (const ev of this.events) if (after === undefined || ev.seq > after) fn(ev);
    this.subs.add(fn);
    return () => this.subs.delete(fn);
  }

  brain(name, settings = {}) {
    const cfg = this.rt.cfg;
    const wanted = name ?? settings.provider ?? cfg.agent?.provider ?? cfg.provider.name;
    const p = cfg.providers.find((x) => x.name === wanted);
    if (!p) throw new Error(`unknown provider "${wanted}"`);
    if (p.realtime) {
      if (!cfg.agent?.realtime) throw new Error(`provider "${wanted}" is a realtime brain; enable agent.realtime in the config first`);
      return new RealtimeBrain(p);
    }
    return new ChatBrain(plannerConfig(p, settings));
  }

  // Start a run. A run already in progress is stopped first: a new instruction replaces it.
  start(instruction, { provider, maxTurns } = {}) {
    if (typeof instruction !== "string" || !instruction.trim()) throw new Error("instruction is required");
    const settings = agentSettings(this.rt);
    const brain = this.brain(provider, settings);
    if (this.active && !this.active.result) this.active.stop();
    const run = new AgentRun({
      id: randomUUID(), instruction, brain, rt: this.rt, emit: (e) => this.publish(e),
      maxTurns: maxTurns ?? settings.maxTurns, system: systemPrompt(settings, this.memory),
    });
    run.start().then(() => { try { this.memory.remember(run); } catch (e) { this.rt.log?.(`agent: memory not saved: ${e.message}`); } });
    this.runs.set(run.id, run);
    if (this.runs.size > 50) this.runs.delete(this.runs.keys().next().value);
    this.active = run;
    return run;
  }

  find(id) { return id ? this.runs.get(id) : this.active; }

  // Steer the run; a finished run cannot change course, so the text starts a new run.
  steer(id, text) {
    if (typeof text !== "string" || !text.trim()) throw new Error("text is required");
    const run = this.find(id);
    if (!run) return null;
    if (run.result) return this.start(text, { provider: run.brain.name });
    run.steer(text);
    return run;
  }

  stop(id) {
    const run = this.find(id);
    if (run && !run.result) run.stop();
    return run;
  }
}
