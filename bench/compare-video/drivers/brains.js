// One OpenSkydive, three planners ("brains"), for the model comparison (COMPARE_SET=brains):
//   live      a Gemini Live provider (agent.realtime): the app window streams into the session as video
//   claude    the attached Claude Code decider (`openskydive claude`): a run sent without a provider is
//             delegated to it, and it sees the app through MCP observe screenshots
//   deepseek  a hosted chat provider: the built-in planner sends a screenshot with each observe
// Each take goes through POST /agent like the osd driver; only the brain differs. The provider names
// default to this host's config and can be changed with COMPARE_LIVE_PROVIDER / COMPARE_CHAT_PROVIDER.
import { OSD, closeOsdBar } from "./common.js";

const BASE = process.env.OPENSKYDIVE_URL || "http://127.0.0.1:18790";
// The decider's model alias as Claude Code names it (its banner said "Opus 5.5" on 2026-12-18).
const CLAUDE_NAMES = { opus: "Opus 5.5", sonnet: "Sonnet 5.5", haiku: "Haiku 5.5" };

async function api(path, body) {
  const res = await fetch(BASE + path, body === undefined ? {} : {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body),
  });
  const j = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(`OpenSkydive ${path}: ${res.status} ${j.error ?? ""}`);
  return j;
}

function brain({ id, name, provider, how }) {
  return {
    id, name, family: "osd", keep: [OSD],

    async info() {
      const health = await api("/health");
      const d = await api("/agent/decider");
      if (!provider) {
        const b = d.bridges?.find((x) => x.active);
        if (!b) throw new Error("no Claude Code decider attached: start one with `openskydive claude`");
        return { version: health.version, model: `Claude ${CLAUDE_NAMES[b.model] ?? b.model} · Claude Code over MCP`, note: how };
      }
      const p = d.providers?.find((x) => x.name === provider);
      if (!p) throw new Error(`provider "${provider}" is not configured`);
      return { version: health.version, model: p.model, note: how };
    },

    async arm() {},

    async start(instruction, { submit = true } = {}) {
      if (!submit) return null;
      const t0 = Date.now();
      // Without a provider the run is delegated to the attached MCP agent (src/agent/channel.js).
      this.runId = (await api("/agent", { instruction, thread: "new", ...(provider && { provider }) })).run_id;
      return t0;
    },

    async status() {
      const { runs } = await api("/agent/runs", {});
      const r = runs.find((x) => x.run_id === this.runId);
      return r?.result ? { state: "done", text: r.result.text ?? "" } : { state: "running" };
    },

    // What the brain did up to the end of the take: model turns, tool calls, video frames sent.
    async stats() {
      const { runs } = await api("/agent/runs", {});
      const r = runs.find((x) => x.run_id === this.runId)?.result;
      if (!r) return null;
      return { turns: r.turns, tool_calls: r.tool_calls, video_frames: r.video_frames ?? null };
    },

    async stop() {
      if (this.runId) await api("/agent/stop", { run_id: this.runId }).catch(() => null);
    },

    async disarm() {
      await closeOsdBar();
    },
  };
}

export const live = brain({ id: "live", name: "Gemini Live",
  provider: process.env.COMPARE_LIVE_PROVIDER || "gemini-live", how: "live video stream, 1 fps" });
export const claude = brain({ id: "claude", name: "Claude", provider: null, how: "screenshot per observe" });
export const deepseek = brain({ id: "deepseek", name: "DeepSeek",
  provider: process.env.COMPARE_CHAT_PROVIDER || "deepseek-aisa", how: "screenshot per observe" });
