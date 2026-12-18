import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Account } from "../src/account/index.js";
import { Cloud } from "../src/account/cloud.js";
import { cleanNotices } from "../src/account/notices.js";
import { fakeAccountServer, GIFT_NOTICE } from "./fake-account-server.js";

async function signedIn(t, notices) {
  const fake = await fakeAccountServer({ plan: "trial", notices }).start();
  t.after(() => { fake.closeAllConnections(); fake.close(); });
  const dir = mkdtempSync(join(tmpdir(), "osd-notices-"));
  const cfg = { account: { api: fake.base, file: join(dir, "account.json") }, providers: [], logDir: dir };
  const account = new Account({ cfg, port: 18790, deps: { playbookDir: join(dir, "playbooks") } });
  const { url } = account.login();
  const back = new URL((await fetch(url, { redirect: "manual" })).headers.get("location"));
  await account.callback(back.searchParams);
  return { fake, account, cfg, dir };
}

test("a refresh brings the account's notices into the status, and seen removes them for good", async (t) => {
  const { fake, account } = await signedIn(t, [GIFT_NOTICE]);
  assert.deepEqual(account.status().notices, [], "nothing before the first refresh");
  await account.refresh();
  const [n] = account.status().notices;
  assert.equal(n.id, "n-gift");
  assert.equal(n.action, "support_chat");
  assert.match(n.texts["zh-CN"].title, /2,000/);
  await account.notices.seen("n-gift");
  assert.deepEqual(account.status().notices, []);
  assert.deepEqual(fake.state.seen, ["n-gift"]);
  await account.refresh();
  assert.deepEqual(account.status().notices, [], "the server no longer returns it");
});

test("the skills poll also pulls notices; signing out hides them", async (t) => {
  const { fake, account, dir } = await signedIn(t, []);
  const cloud = new Cloud(account, { logDir: dir, version: "test", playbookDir: join(dir, "playbooks") });
  fake.state.notices.push(GIFT_NOTICE);
  await cloud.pullSkills();
  assert.equal(account.status().notices.length, 1);
  await account.logout();
  assert.deepEqual(account.status().notices, []);
});

test("a server without the notices route reads as none and a refresh still succeeds", async (t) => {
  const { fake, account } = await signedIn(t, []);
  const real = fake.listeners("request")[0];
  fake.removeAllListeners("request");
  fake.on("request", (req, res) => (req.url.startsWith("/api/openskydive/notices") ? (res.writeHead(404), res.end("{}")) : real(req, res)));
  const s = await account.refresh();
  assert.equal(s.plan, "trial");
  assert.deepEqual(s.notices, []);
});

test("cleanNotices drops malformed entries and unknown actions, and keeps at most five", () => {
  const ok = (id) => ({ id, texts: { en: { title: "t", body: "b" } }, action: "open_url" });
  const out = cleanNotices([null, { id: 1, texts: {} }, { id: "x", texts: { en: { body: "  " } } }, ...["a", "b", "c", "d", "e", "f"].map(ok)]);
  assert.deepEqual(out.map((n) => n.id), ["a", "b", "c", "d", "e"]);
  assert.equal(out[0].action, null);
});
