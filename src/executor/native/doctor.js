// `openskydive doctor` lines for both executor backends. The active one is marked; the other is
// still checked so a user can compare. The native check starts the helper in the background when
// it is not running, then asks it for the Finder's AX tree and window hash: those answer whether
// the helper holds Accessibility and Screen Recording (it never prompts by itself).
import { existsSync } from "node:fs";
import { validate } from "../runtime.js";
import { NativeExecutor } from "../native.js";
import { DEFAULT_SOCKET, findHelper, helperCandidates } from "./helper.js";

const PROBE_APP = "com.apple.finder";

export async function doctorLines(cfg, deps = {}) {
  const active = cfg.backend ?? "chatgpt";
  const tag = (b) => `executor[${b}${b === active ? ", active" : ""}]`;
  const lines = [];
  try {
    const l = (deps.validate ?? validate)(cfg.app);
    lines.push(`${tag("chatgpt")}  computer-use runtime found in ${l.app}`);
  } catch (e) {
    lines.push(`${tag("chatgpt")}  NOT READY: ${e.message}`);
  }
  lines.push(...(await nativeLines(cfg, tag("native"), deps)));
  return lines;
}

async function nativeLines(cfg, tag, deps) {
  const socket = cfg.socket ?? DEFAULT_SOCKET;
  const exists = deps.exists ?? existsSync;
  const app = (deps.findHelper ?? findHelper)(cfg.nativeApp);
  if (!app && !exists(socket)) {
    return [`${tag}  NOT READY: OpenSkydiveNative.app not found (looked in ${helperCandidates(cfg.nativeApp).join(", ")})`];
  }
  const x = deps.executor ?? new NativeExecutor({ ...cfg, socket, timeoutMs: 10000 }, () => {});
  const out = [`${tag}  helper ${app ?? "(not found on disk; a running helper answers)"} at ${socket}`];
  try {
    try {
      await x.client.call("reset", {}, { timeoutMs: 10000 });
      out.push(`${tag}  helper answers`);
    } catch (e) {
      out.push(`${tag}  NOT READY: ${e.message}`);
      return out;
    }
    out.push(`${tag}  accessibility: ${await probe(() => x.ax(PROBE_APP, false))}`);
    out.push(`${tag}  screen recording: ${await probe(() => x.hash(PROBE_APP))}`);
  } finally {
    await x.close();
  }
  return out;
}

async function probe(fn) {
  try {
    await fn();
    return "ok";
  } catch (e) {
    const err = e.native ?? e.message;
    return /^permission:/.test(err) ? `NOT GRANTED (${err})` : `unknown (${err})`;
  }
}
