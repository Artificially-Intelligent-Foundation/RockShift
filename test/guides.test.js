import { test } from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { TOOLS } from "../src/tools.js";
import { TOGETHER_TOOL } from "../src/agent/together.js";
import { listPatterns } from "../src/sheet.js";
import { SHEET_STEPS, CHARTS } from "../src/sheetwrite.js";
import { OPS as JIANYING_OPS } from "../src/jianying/step.js";
import { GUIDE_IDS, guidePath, resolveGuideId, listGuides, getGuide, guidesRoute } from "../src/guides.js";

async function startGuidesServer() {
  const srv = createServer((req, res) => guidesRoute(req, res, new URL(req.url, `http://${req.headers.host}`)));
  await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
  return { base: `http://127.0.0.1:${srv.address().port}`, srv };
}

test("every core tool has a guide, links to it, and cannot drift from its schema", () => {
  const coreTools = ["observe", "act"].map((n) => TOOLS.find((t) => t.name === n));
  for (const tool of [...coreTools, TOGETHER_TOOL]) {
    assert.ok(tool, "core tool missing");
    const g = getGuide(tool.name);
    assert.ok(g, `missing guide for tool ${tool.name}`);
    assert.ok(tool.description.includes(guidePath(tool.name)), `${tool.name} description must link ${guidePath(tool.name)}`);
    for (const prop of Object.keys(tool.inputSchema?.properties ?? {})) {
      assert.ok(g.markdown.includes(`\`${prop}\``), `${tool.name} guide missing schema property ${prop}`);
    }
  }
});

test("specialized guides stay in sync with Jianying ops, sheet steps, chart types and patterns", () => {
  const jy = getGuide("jianying");
  assert.ok(jy);
  for (const op of JIANYING_OPS) assert.ok(jy.markdown.includes(`\`${op}\``), `jianying guide missing op ${op}`);

  const sh = getGuide("sheet");
  assert.ok(sh);
  for (const step of ["fill", ...SHEET_STEPS]) assert.ok(sh.markdown.includes(`\`${step}\``), `sheet guide missing step ${step}`);
  for (const chart of Object.keys(CHARTS)) assert.ok(sh.markdown.includes(`\`${chart}\``), `sheet guide missing chart ${chart}`);
  for (const pat of listPatterns()) assert.ok(sh.markdown.includes(`\`${pat.name}\``), `sheet guide missing pattern ${pat.name}`);
});

test("resolveGuideId handles canonical names, aliases, case and unknown ids", () => {
  assert.equal(resolveGuideId("OBSERVE"), "observe");
  assert.equal(resolveGuideId("excel"), "sheet");
  assert.equal(resolveGuideId("write"), "sheet");
  assert.equal(resolveGuideId("strokes"), "draw");
  assert.equal(resolveGuideId("wechat"), "act");
  assert.equal(resolveGuideId("unknown-cap"), null);
  assert.equal(getGuide("unknown-cap"), null);
  assert.deepEqual(listGuides().map((g) => g.id), GUIDE_IDS);
});

test("HTTP GET /guides and /guides/:id/agent.md serve markdown, JSON, HEAD, 404 and 405", async () => {
  const { base, srv } = await startGuidesServer();
  try {
    const idx = await fetch(`${base}/guides`);
    assert.equal(idx.status, 200);
    assert.match(idx.headers.get("content-type"), /^text\/markdown/);
    const idxText = await idx.text();
    for (const id of GUIDE_IDS) assert.ok(idxText.includes(`${base}${guidePath(id)}`), `index missing ${id}`);

    const idxJson = await fetch(`${base}/guides`, { headers: { accept: "application/json" } });
    assert.equal(idxJson.status, 200);
    assert.match(idxJson.headers.get("content-type"), /^application\/json/);
    const data = await idxJson.json();
    assert.deepEqual(data.guides.map((g) => g.id), GUIDE_IDS);

    const idxQueryJson = await fetch(`${base}/guides?format=json`);
    assert.equal(idxQueryJson.status, 200);
    assert.equal((await idxQueryJson.json()).guides.length, GUIDE_IDS.length);

    const md1 = await fetch(`${base}/guides/observe/agent.md`);
    assert.equal(md1.status, 200);
    assert.match(md1.headers.get("content-type"), /^text\/markdown/);
    const body1 = await md1.text();
    assert.match(body1, /^# observe — /);

    const mdShort = await fetch(`${base}/guides/observe`);
    assert.equal(mdShort.status, 200);
    assert.equal(await mdShort.text(), body1);

    const alias = await fetch(`${base}/guides/excel/agent.md`);
    assert.equal(alias.status, 200);
    assert.match(await alias.text(), /^# sheet — /);

    const head = await fetch(`${base}/guides/act/agent.md`, { method: "HEAD" });
    assert.equal(head.status, 200);
    assert.equal(await head.text(), "");

    const missing = await fetch(`${base}/guides/nope/agent.md`);
    assert.equal(missing.status, 404);
    assert.match(await missing.text(), /Available guides:/);

    const badMethod = await fetch(`${base}/guides/observe/agent.md`, { method: "POST" });
    assert.equal(badMethod.status, 405);
    assert.equal(badMethod.headers.get("allow"), "GET, HEAD");
  } finally {
    srv.closeAllConnections();
    srv.close();
  }
});
