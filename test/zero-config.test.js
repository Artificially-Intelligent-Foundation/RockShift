import { test, after } from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { Vision } from "../src/vision/index.js";
import { plannerName } from "../src/agent/planner-pick.js";

const closers = [];
after(() => { for (const c of closers) c(); });
const LOCAL = { name: "local-qwen4", baseUrl: "http://127.0.0.1:1/v1", model: "qwen4", convention: "norm1000" };
const CLOUD_PROVIDER = "custom-fallback";

test("a saved account cannot select an unconfigured planner", () => {
  const cfg = { provider: LOCAL, providers: [LOCAL], agent: {} };
  const rt = { cfg, account: { token: "old", hostedProvider: () => "openskydive-cloud" } };
  assert.equal(plannerName(rt), LOCAL.name);
});

// A tiny PNG header (imageSize reads only the IHDR size).
function png(w, h) {
  const b = Buffer.alloc(33);
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52]).copy(b);
  b.writeUInt32BE(w, 16); b.writeUInt32BE(h, 20);
  return b;
}

test("vision grounds on the fallback when the local vision model is unreachable", async () => {
  const seen = [];
  const server = createServer((req, res) => {
    seen.push(req.headers.authorization);
    req.resume().on("end", () => {
      res.writeHead(200, { "content-type": "application/json" });
      res.end(JSON.stringify({ choices: [{ message: { content: '{"point_2d": [500, 250]}' } }] }));
    });
  });
  await new Promise((ok) => server.listen(0, "127.0.0.1", ok));
  closers.push(() => server.close());
  const hosted = { name: CLOUD_PROVIDER, baseUrl: `http://127.0.0.1:${server.address().port}/v1`, model: "m", apiKey: "osd_x", convention: "norm1000", stream: false };
  const none = new Vision(LOCAL);
  await assert.rejects(none.locate(png(200, 100), "the OK button"), /fetch failed|ECONNREFUSED/);
  const v = new Vision(LOCAL, { fallback: () => hosted });
  const r = await v.locate(png(200, 100), "the OK button");
  assert.deepEqual(r.point, [100, 25]);
  assert.equal((await v.check(png(200, 100), "Is it open?")).raw.length > 0, true);
  assert.deepEqual(seen, ["Bearer osd_x", "Bearer osd_x"]);
});
