// Live video for a realtime brain: while a run works on an app, its window is sent to the model
// session as a stream of frames (realtimeInput video, at most 1 fps on Gemini Live), so the model
// sees what changes on screen between and during its tool calls instead of only the screenshots
// it asks for. Each frame is one single-shot capture (no capture stream stays open), sent only
// when it differs from the last one. Frames are taken with the helper's `frame` op directly, so
// they never replace the frame size that pixel clicks are mapped through (native.js lastSize).
// Only apps the run has already read or acted on successfully are watched; stop() ends the pump
// and resets the watched apps, which clears the helper's frame state and share indicator.

const DEFAULT_FPS = 1;
const DEFAULT_WIDTH = 1024;

export class VideoPump {
  // send(base64Png) -> true when the frame went into the session; capture(app, maxWidth) -> base64 PNG.
  constructor({ send, capture, reset = async () => {}, fps = DEFAULT_FPS, maxWidth = DEFAULT_WIDTH, log = () => {}, timers = globalThis }) {
    Object.assign(this, { send, capture, reset, maxWidth, log, timers });
    this.intervalMs = Math.max(250, Math.round(1000 / Math.min(fps, 4)));
    this.app = null;
    this.apps = new Set();
    this.last = null;
    this.busy = false;
    this.sent = 0;
    this.failed = 0;
    this.timer = null;
    this.stopped = false;
  }

  // Follow `app` from now on: the newest app the run touched is the one on screen for the model.
  watch(app) {
    if (this.stopped || !app) return;
    if (app !== this.app) this.last = null;
    this.app = app;
    this.apps.add(app);
    if (!this.timer) {
      this.timer = this.timers.setInterval(() => this.tick(), this.intervalMs);
      this.timer.unref?.();
    }
    this.tick();
  }

  // Before a turn: when the model has no frame of the app it now works on, wait for one, so the
  // first frame reaches the session ahead of the tool results that name the app.
  async flush() {
    if (this.stopped || !this.app || this.last !== null) return;
    await (this.inflight ?? this.tick());
    if (this.last === null && !this.failed) await this.tick();
  }

  // One frame, unless the previous capture is still running. Never throws.
  tick() {
    if (this.busy || this.stopped || !this.app) return this.inflight ?? Promise.resolve();
    this.busy = true;
    this.inflight = this.grab().finally(() => { this.inflight = null; });
    return this.inflight;
  }

  async grab() {
    const app = this.app;
    try {
      const png = await this.capture(app, this.maxWidth);
      if (this.stopped || app !== this.app || !png || png === this.last) return;
      if (this.send(png)) { this.last = png; this.sent++; }
    } catch (e) {
      // A window that closed or an app that quit stops the frames until the run touches an app again.
      if (this.failed++ === 0) this.log(`video: frame of ${app} failed: ${e.message}`);
    } finally { this.busy = false; }
  }

  async stop() {
    if (this.stopped) return;
    this.stopped = true;
    if (this.timer) this.timers.clearInterval(this.timer);
    this.timer = null;
    for (const app of this.apps) await this.reset(app).catch(() => {});
    this.apps.clear();
  }
}

// The pump for a run, or null: only a brain that takes frames (RealtimeBrain with video on) on an
// executor that captures frames alongside other requests to the same app (the macOS native helper).
export function videoFor(brain, rt) {
  const cfg = brain?.video;
  const x = rt?.engine?.x;
  if (!cfg || typeof brain.sendFrame !== "function" || !x?.concurrent || typeof x.op !== "function") return null;
  return new VideoPump({
    send: (png) => brain.sendFrame(png),
    capture: async (app, maxWidth) => (await x.op("frame", { app, max_width: maxWidth })).png,
    reset: (app) => x.reset(app),
    fps: cfg.fps, maxWidth: cfg.maxWidth,
    log: (m) => rt.log?.(m),
  });
}
