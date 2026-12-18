// Realtime brain (optional, disabled by default): Gemini Live over a WebSocket, behind the same
// turn() interface as ChatBrain. The session is stateful, so each turn sends only what is new
// since the last one: user text and screenshots as client content, tool results as tool
// responses. Enable with `agent.realtime: true` and a provider like
//   { "name": "gemini-live", "realtime": "gemini-live", "model": "gemini-3.1-flash-live-preview",
//     "apiKeyEnv": "GEMINI_API_KEY" }
// Live models answer in audio only (TEXT is refused at setup), so the default is AUDIO with
// output transcription, which arrives as the text stream. Smoke-tested 2026-12-15 on
// gemini-3.1-flash-live-preview: three tool calls in the first turn, final answer in the second.
// Live video (on unless the provider sets `"video": false`; `{ "fps": 1, "maxWidth": 1024, "minTiles": 0 }` tunes
// it): while a run works on an app, video.js streams its window into the session as realtimeInput
// video frames (from the helper's ScreenCaptureKit stream). Live takes video into a user turn only:
// frames that arrive while a tool call waits are ignored by the answer to its tool response. So when
// new frames arrived since the last user turn, the tool responses are followed by a short user turn
// (VIDEO_TURN) that carries the newest frame inline; its answer replaces the interrupted one (the
// same path as a steer). The inline copy is what makes the model see it: realtimeInput is not
// ordered against client content, and a user turn that relied on the streamed frame alone read a
// code word shown only in the frame 3 to 5 times in 10, against 9 in 10 with the frame inline
// (2026-12-17, gemini-3.1-flash-live-preview, TextEdit). Frames never trigger a turn themselves, and
// the session uses a sliding context window, since audio-video sessions end after about 2 minutes
// without one.
// Mars-Live (`"realtime": "mars-live"`, added by the account for a running plan, docs/account.md) opens the
// account's hosted live session at baseUrl with the device token as a bearer header, never in the URL.
// Its refusals are close codes 4000 + an HTTP status (4401 sign in again, 4402 no plan or credits used up)
// with the message to show as the reason.
import { resolveApiKey } from "../config.js";

const URL_BASE = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent";

export class RealtimeBrain {
  constructor(cfg) {
    this.name = cfg.name;
    this.model = cfg.model.startsWith("models/") ? cfg.model : `models/${cfg.model}`;
    this.apiKey = resolveApiKey(cfg);
    this.modality = cfg.responseModality ?? "AUDIO";
    this.url = cfg.baseUrl || URL_BASE; // the app may store an empty baseUrl
    this.hosted = cfg.realtime === "mars-live";
    this.ws = null;
    this.sent = 0; // messages already in the session
    this.handlers = null;
    this.video = cfg.video === false ? null : { fps: cfg.video?.fps ?? 1, maxWidth: cfg.video?.maxWidth ?? 1024, ...(cfg.video?.minTiles != null && { minTiles: cfg.video.minTiles }) };
    this.usage = { prompt: 0, response: 0, image: 0, turns: 0 }; // summed over the run's generations
    this.idleMs = cfg.idleMs ?? 45000; // silence while waiting for an answer before a nudge (turn below)
  }

  // Live reports each generation's use in usageMetadata, next to its turnComplete (which comes after
  // a toolCall, so after the turn ended here). promptTokenCount is the whole context then, so a
  // video frame (60 IMAGE tokens at 1024 px, measured 2026-12-18) is paid again in every later
  // generation of the session: the sum is what the run is billed for input.
  addUsage(u) {
    if (!u) return;
    const image = (u.promptTokensDetails ?? []).filter((d) => /IMAGE|VIDEO/.test(d.modality)).reduce((n, d) => n + (d.tokenCount ?? 0), 0);
    Object.assign(this.usage, { prompt: this.usage.prompt + (u.promptTokenCount ?? 0), response: this.usage.response + (u.responseTokenCount ?? 0), image: this.usage.image + image, turns: this.usage.turns + 1 });
  }

  // One video frame (base64 JPEG or PNG) into the open session; false while there is none.
  sendFrame(data, mimeType = "image/png") {
    if (!this.ws || this.ws.readyState !== 1) return false;
    this.ws.send(JSON.stringify({ realtimeInput: { video: { data, mimeType } } }));
    this.frameAt = Date.now(); // a frame the next user turn takes in
    this.frame = { mimeType, data };
    return true;
  }

  async connect(messages, tools) {
    if (this.ws) return;
    // Node gained a global WebSocket in 22; the apps bundle a newer Node, a CLI install may run 20.
    if (typeof globalThis.WebSocket !== "function") throw new Error(`${this.name}: live video needs Node 22 or later (this is Node ${process.versions.node})`);
    const ws = this.hosted
      ? new WebSocket(this.url, { headers: { authorization: `Bearer ${this.apiKey ?? ""}` } })
      : new WebSocket(`${this.url}?key=${encodeURIComponent(this.apiKey ?? "")}`);
    await new Promise((ok, fail) => { ws.onopen = ok; ws.onerror = () => fail(new Error(`${this.name}: websocket failed`)); });
    const base = messages.find((m) => m.role === "system")?.content;
    const system = base && this.video ? `${base}\n\n${VIDEO_NOTE}` : base;
    const setup = {
      model: this.model,
      generationConfig: { responseModalities: [this.modality] },
      ...(this.modality === "AUDIO" && { outputAudioTranscription: {} }),
      ...(this.video && { contextWindowCompression: { slidingWindow: {} } }),
      ...(system && { systemInstruction: { parts: [{ text: system }] } }),
      tools: [{ functionDeclarations: tools.map((t) => ({ name: t.function.name, description: t.function.description, parameters: t.function.parameters })) }],
    };
    ws.send(JSON.stringify({ setup }));
    await new Promise((ok, fail) => {
      ws.onmessage = async (m) => { const v = JSON.parse(await text(m.data)); if (v.setupComplete) ok(); };
      ws.onclose = (e) => fail(closeError(this.name, e, "closed during setup"));
    });
    ws.onmessage = async (m) => { const v = JSON.parse(await text(m.data)); this.addUsage(v.usageMetadata); this.handlers?.(v); };
    ws.onclose = (e) => { this.ws = null; this.handlers?.({ closed: { code: e.code, reason: e.reason } }); };
    if (this.closed) { ws.close(); throw new Error(`${this.name}: closed`); }
    this.ws = ws;
    this.frameAt = null; // frames of an earlier session are not in this one
    this.sent = messages.findIndex((m) => m.role !== "system");
  }

  // Send the messages added since the last turn, then collect the model's answer.
  async turn({ messages, tools, signal, onText, onToolCall }) {
    const t0 = Date.now();
    const reconnect = !this.ws;
    // Session setup takes about a second; stop and steer must not wait for it.
    let off;
    const aborted = new Promise((_, fail) => {
      if (signal?.aborted) return fail(signal.reason);
      off = () => fail(signal.reason);
      signal?.addEventListener("abort", off, { once: true });
    });
    try { await Promise.race([this.connect(messages, tools), aborted]); } finally { signal?.removeEventListener("abort", off); }
    aborted.catch(() => {});
    const fresh = messages.slice(this.sent);
    this.sent = messages.length;
    // A new session (first turn, or after an interrupt closed the old one) has no pending tool
    // calls, so earlier tool results travel as user text instead of tool responses.
    const responses = reconnect ? [] : fresh.filter((m) => m.role === "tool").map((m) => ({ id: m.tool_call_id, name: this.names?.[m.tool_call_id] ?? "tool", response: { result: m.content } }));
    const parts = fresh.filter((m) => m.role === "user" || (reconnect && m.role === "tool"))
      .flatMap((m) => (m.role === "tool" ? [{ text: `Tool result: ${m.content}` }] : toParts(m.content)));
    if (this.video && this.frameAt && responses.length && !parts.length) parts.push({ text: VIDEO_TURN });
    // The newest frame rides in the user turn itself: realtimeInput is not ordered against client
    // content, and a turn sent after a frame took it in only 3 to 5 times in 10 (TextEdit code word).
    if (parts.length && this.frameAt) { parts.push({ inlineData: this.frame }); this.frameAt = null; }
    if (responses.length) this.ws.send(JSON.stringify({ toolResponse: { functionResponses: responses } }));
    if (parts.length) this.ws.send(JSON.stringify({ clientContent: { turns: [{ role: "user", parts }], turnComplete: true } }));
    let out = "";
    let firstTokenMs = null;
    const calls = [];
    // Tool responses plus new user input in one turn yield two completions; the first is empty.
    let interrupted = responses.length > 0 && parts.length > 0;
    this.names ??= {};
    return new Promise((ok, fail) => {
      // Live sometimes goes silent while we wait (a run on Notes, 2026-12-18: an empty completion, then nothing
      // until the server closed the session for "client inactivity" 130 s later). After idleMs without a message
      // we nudge once with a user turn; a second silence ends the turn with an error instead of a hung run.
      let nudged = false;
      let idle = null;
      const arm = () => {
        clearTimeout(idle);
        idle = setTimeout(() => {
          if (nudged) return end(null, new Error(`${this.name}: no answer for ${Math.round(this.idleMs / 1000)} s`));
          nudged = true;
          interrupted = false;
          this.ws?.send(JSON.stringify({ clientContent: { turns: [{ role: "user", parts: [{ text: NUDGE }] }], turnComplete: true } }));
          arm();
        }, this.idleMs);
      };
      const end = (v, e) => { clearTimeout(idle); this.handlers = null; signal?.removeEventListener("abort", abort); e ? fail(e) : ok(v); };
      arm();
      const abort = () => { this.ws?.close(); this.ws = null; end(null, signal.reason); };
      signal?.addEventListener("abort", abort, { once: true });
      this.handlers = (v) => {
        if (v.closed) return end(null, closeError(this.name, v.closed));
        arm();
        const sc = v.serverContent;
        const delta = (sc?.modelTurn?.parts ?? []).map((p) => p.text ?? "").join("") + (sc?.outputTranscription?.text ?? "");
        if (delta) { firstTokenMs ??= Date.now() - t0; out += delta; onText?.(delta); }
        for (const fc of v.toolCall?.functionCalls ?? []) {
          firstTokenMs ??= Date.now() - t0;
          const call = { id: fc.id ?? `rt_${calls.length}_${Date.now().toString(36)}`, type: "function", function: { name: fc.name, arguments: JSON.stringify(fc.args ?? {}) } };
          this.names[call.id] = fc.name;
          calls.push(call);
          onToolCall?.(call, calls.length - 1);
        }
        // A generation cut short by our new input reports interrupted, and its turnComplete
        // carries nothing: the answer to the new input follows, so wait for that one.
        // Text it said before the cut belongs to the dropped generation, not to the answer.
        if (sc?.interrupted) { interrupted = true; out = ""; return; }
        if (sc?.turnComplete && !out && !calls.length && interrupted) { interrupted = false; return; }
        // Live waits for tool responses after a toolCall, so that ends this turn too.
        if (sc?.turnComplete || v.toolCall) end({ text: out.trim(), toolCalls: calls, finishReason: v.toolCall ? "tool_calls" : "stop", ms: Date.now() - t0, firstTokenMs });
      };
    });
  }

  // Ends the session; also one still being set up, which closes itself when setup completes.
  close() { this.closed = true; this.ws?.close(); this.ws = null; }
}

export const NUDGE = "(Continue with the task.)";

export const VIDEO_TURN = "(Tool results are in; the live video shows the app as it is now. Continue.)";

export const VIDEO_NOTE = "Live video: once you have read or acted on an app, you also receive its window as video " +
  "frames, about one per second, showing it as it is now. Use them to see what changed and whether a step worked, " +
  "and observe again only when you need element numbers or a screenshot to click pixels on: pixel coordinates " +
  "always refer to the last screenshot an observe or action returned, never to a video frame.";

// A hosted refusal (4401/4402) reads as its reason, with code "no_plan" for 4402 as a task without a plan has.
function closeError(name, e, what = "session closed") {
  if (e.code === 4402 || e.code === 4401) return Object.assign(new Error(e.reason || `${name}: ${what} (${e.code})`), { code: e.code === 4402 ? "no_plan" : "signed_out" });
  return new Error(`${name}: ${what} (${e.code} ${e.reason})`);
}

async function text(data) { return typeof data === "string" ? data : Buffer.from(await data.arrayBuffer?.() ?? data).toString("utf8"); }

function toParts(content) {
  if (typeof content === "string") return [{ text: content }];
  return content.map((c) => {
    if (c.type === "text") return { text: c.text };
    const m = /^data:([^;]+);base64,(.*)$/.exec(c.image_url.url);
    return { inlineData: { mimeType: m[1], data: m[2] } };
  });
}
