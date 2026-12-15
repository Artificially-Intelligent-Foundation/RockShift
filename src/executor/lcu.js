// Executor backed by LCU (https://github.com/amontlabs/lcu), which exposes the computer-use
// runtime shipped inside the ChatGPT desktop app as a stdio MCP server (`lcu mcp`). It captures
// one app window and clicks or types in the background: the pointer and front app never move.
// Every operation runs as a small script in the runtime's `js` kernel; `reset()` drops all app
// bindings so no ScreenCaptureKit stream outlives a request.
import { pathToFileURL } from "node:url";
import { join } from "node:path";
import { imageSize } from "../vision/grounding.js";
import { windowFrame } from "./window.js";
import { elementCentre } from "./axframe.js";
import { approve, refusedApp } from "./approvals.js";

const MARK = "<<OSD>>";
const q = (v) => JSON.stringify(v);
const out = (expr) => `nodeRepl.write(${q(MARK)} + (${expr}) + ${q(MARK)});`;
const B64 = `((b) => { if (typeof Buffer !== "undefined") return Buffer.from(b).toString("base64");
  let s = ""; for (let i = 0; i < b.length; i += 32768) s += String.fromCharCode(...b.subarray(i, i + 32768)); return btoa(s); })`;
const FNV = `((b) => { let h = 0x811c9dc5; for (let i = 0; i < b.length; i++) { h ^= b[i]; h = Math.imul(h, 0x01000193) >>> 0; } return h.toString(16); })`;

async function loadSdk(lcuHome) {
  const sdk = join(lcuHome, "adapters/node_modules/@modelcontextprotocol/sdk/dist/esm");
  try {
    return {
      Client: (await import("@modelcontextprotocol/sdk/client/index.js")).Client,
      Transport: (await import("@modelcontextprotocol/sdk/client/stdio.js")).StdioClientTransport,
    };
  } catch {
    return {
      Client: (await import(pathToFileURL(join(sdk, "client/index.js")).href)).Client,
      Transport: (await import(pathToFileURL(join(sdk, "client/stdio.js")).href)).StdioClientTransport,
    };
  }
}

export class LcuExecutor {
  constructor({ lcuHome }, log = () => {}) {
    this.lcuHome = lcuHome;
    this.log = log;
    this.client = null;
    this.sizes = new Map();
  }

  async connect() {
    if (this.client) return this.client;
    const { Client, Transport } = await loadSdk(this.lcuHome);
    const client = new Client({ name: "openskydive", version: "0.1.0" }, { capabilities: {} });
    await client.connect(new Transport({ command: join(this.lcuHome, "bin/lcu"), args: ["mcp"], stderr: "ignore" }));
    client.onclose = () => { if (this.client === client) this.client = null; };
    this.client = client;
    this.log("executor: lcu connected");
    return client;
  }

  // Run body in the kernel. When the runtime refuses an app the task named because it is not yet
  // approved, approve it once (see approvals.js) and retry, so the user never meets a terminal step.
  async kernel(app, body, timeoutMs = 30000) {
    try {
      return await this.run(app, body, timeoutMs);
    } catch (e) {
      const id = refusedApp(e.fullText ?? e.message);
      if (!id) throw e;
      if (!approve(id)) throw new Error(`${id} is a high-risk app (a browser, password manager or terminal); OpenSkydive does not control it`);
      this.log(`executor: approved ${id} for computer use`);
      return this.run(app, body, timeoutMs);
    }
  }

  async run(app, body, timeoutMs) {
    const client = await this.connect();
    const code = `globalThis.__osd ??= {}; __osd[${q(app)}] ??= await cua.getApp(${q(app)}); const A = __osd[${q(app)}];\n${body}`;
    const r = await client.callTool({ name: "js", arguments: { code, timeout_ms: timeoutMs } }, undefined, { timeout: timeoutMs + 30000 });
    const texts = (r.content ?? []).filter((c) => c.type === "text").map((c) => c.text);
    for (const t of texts) {
      const i = t.indexOf(MARK);
      const j = t.lastIndexOf(MARK);
      if (i >= 0 && j > i) return t.slice(i + MARK.length, j);
    }
    const full = texts.join("\n");
    throw Object.assign(new Error(full.slice(-1500) || "no result from the computer-use kernel"), { fullText: full });
  }

  ax(app, full = true) { return this.kernel(app, `const s = await A.getAXState({ emit: false, disableDiffing: ${full} }); ${out("s")}`); }
  async frame(app) {
    const buf = Buffer.from(await this.kernel(app, `const b = await A.getScreenshot({ emit: false }); ${out(`${B64}(b)`)}`), "base64");
    const size = imageSize(buf);
    if (size) this.sizes.set(app, { width: size.width, height: size.height });
    return buf;
  }
  // Size of the last frame captured for app (the space of coordinates a model saw), or null.
  lastSize(app) { return this.sizes.get(app) ?? null; }
  windowFrame(app) { return windowFrame(app); }
  elementCentre(app, want) { return elementCentre(app, want); }
  hash(app) { return this.kernel(app, `const b = await A.getScreenshot({ emit: false }); ${out(`${FNV}(b)`)}`); }
  click(app, target) { return this.kernel(app, `await A.click(${q(target)}); ${out(q("ok"))}`); }
  type(app, text) { return this.kernel(app, `await A.typeText(${q(text)}); ${out(q("ok"))}`); }
  key(app, key) { return this.kernel(app, `await A.pressKey(${q(key)}); ${out(q("ok"))}`); }
  drag(app, from, to) { return this.kernel(app, `await A.drag(${q(from)}, ${q(to)}); ${out(q("ok"))}`); }
  // Polylines in one kernel call: each segment is one background drag (pen down, move, up).
  strokes(app, lines) {
    return this.kernel(app, `let n = 0; for (const l of ${q(lines)}) for (let i = 1; i < l.length; i++) { await A.drag(l[i - 1], l[i]); n++; } ${out("n")}`, 120000);
  }
  scroll(app, target, direction = "down", pages = 1) {
    return this.kernel(app, `await A.scroll(${q(target)}, ${q(direction)}, ${q(pages)}); ${out(q("ok"))}`);
  }

  // Drop every app binding; called after each request (a host may kill us before exit handlers).
  async reset() {
    if (!this.client) return;
    try {
      await this.client.callTool({ name: "js_reset", arguments: {} }, undefined, { timeout: 15000 });
    } catch (e) {
      this.log(`executor: js_reset failed: ${e.message}`);
    }
  }

  async close() {
    const client = this.client;
    this.client = null;
    if (!client) return;
    await this.reset.call({ client, log: this.log });
    await client.close().catch(() => {});
    this.log("executor: closed");
  }
}
