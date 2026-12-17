// A plan in a guarded app (keyguard.js: WeChat) runs through the foreground route: the same engine
// over an executor whose click, type and key go to a FrontSession (executor/front-input.js), which
// brings the app to the front at the first input step and gives the front, the pointer and the
// clipboard back when the plan ends. Reads (frames, OCR, AX, waits) stay in the background.
import { FrontSession } from "./executor/front-input.js";
import { platform } from "./platform/index.js";

// The executor can drive an app in the foreground: the macOS native helper (it keeps the window of
// the last frame), or any executor that brings its own frontSession (tests).
export function canFront(x) {
  if (typeof x?.frontSession === "function") return true;
  return platform.name === "darwin" && x?.windows instanceof Map && typeof x.lastSize === "function" && typeof x.windowFrame === "function";
}

// Started on the first input step. Click pixels are in the last frame captured of the app, as in draw.
async function openSession(x, app) {
  if (typeof x.frontSession === "function") return x.frontSession(app);
  if (!x.lastSize(app)) await x.frame(app);
  const size = x.lastSize(app);
  if (!size) throw new Error(`no window of ${app} to act in; nothing was sent`);
  await x.reset();
  return new FrontSession(app, { size, window: x.windows.get(app) ?? (await x.windowFrame(app)) }).start();
}

export async function frontPlan(engine, args, hooks = {}) {
  const x = engine.x;
  let session = null;
  const open = async () => (session ??= await openSession(x, args.app));
  const fx = Object.create(x);
  fx.click = async (_app, target) => { await (await open()).click(target); return "ok"; };
  fx.type = async (_app, text) => (await open()).type(text);
  fx.key = async (_app, spec) => (await open()).key(spec);
  // One paste per type step: chunks would be separate cmd+V presses for nothing.
  const sub = new engine.constructor(fx, engine.vision, { pollMs: engine.pollMs, typeChunkSize: 1_000_000 });
  sub.front = true;
  try {
    const res = await sub.plan(args, hooks);
    if (session) res.foreground = `${args.app} was in front for this plan; the previous front app, the pointer and the clipboard were restored`;
    return res;
  } finally {
    await session?.end();
  }
}
