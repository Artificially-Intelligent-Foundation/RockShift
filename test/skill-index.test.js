import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { AccountApiError } from "../src/account/api.js";
import { accountRoute } from "../src/account/routes.js";
import { describe, listSkills, readSkill } from "../src/account/skill-index.js";

function fixture() {
  const dir = mkdtempSync(join(tmpdir(), "osd-skills-"));
  const playbooks = join(dir, "playbooks");
  const builtin = join(dir, "builtin");
  mkdirSync(join(playbooks, "synced"), { recursive: true });
  writeFileSync(join(playbooks, "film.md"), "---\ntriggers: 昨天的视频\n---\n# Film\nOpen the draft 排练.\n");
  writeFileSync(join(playbooks, "synced", "film.md"), "---\nname: Film\ntriggers: film\n---\nThe account copy.\n");
  writeFileSync(join(playbooks, "synced", "mail.md"), "---\nname: mail\ndescription: Reply to customer mail.\ntriggers: 回信, reply\n---\nUse a warm tone.\n");
  mkdirSync(join(builtin, "editor"), { recursive: true });
  writeFileSync(join(builtin, "editor", "SKILL.md"), "---\nname: editor\ndescription: Lay clips on a timeline.\nmetadata:\n  triggers: 剪映\n  playbook: true\n---\n# Editor\nUse the jianying step.\n");
  return { playbooks, builtin };
}

test("the list carries names, descriptions, sources and triggers, never a body", () => {
  const { playbooks, builtin } = fixture();
  const { skills } = listSkills(playbooks, builtin);
  assert.deepEqual(skills.map((s) => [s.id, s.source, s.overridden]), [
    ["local:film", "local", false], ["synced:Film", "synced", true], ["synced:mail", "synced", false], ["builtin:editor", "builtin", false],
  ]);
  assert.equal(skills[0].description, "Open the draft 排练.");
  assert.equal(skills[2].description, "Reply to customer mail.");
  assert.deepEqual(skills[2].triggers, ["回信", "reply"]);
  assert.ok(skills.every((s) => !("body" in s) && s.chars > 0));
});

test("one skill reads with its body; an unknown id is null", () => {
  const { playbooks, builtin } = fixture();
  assert.equal(readSkill("builtin:editor", playbooks, builtin).body, "# Editor\nUse the jianying step.");
  assert.equal(readSkill("local:nope", playbooks, builtin), null);
  assert.equal(describe({ body: "## Head\n\n- first step\n" }), "first step");
});

test("routes: skills are for signed-in users only", async () => {
  const { playbooks, builtin } = fixture();
  let token = null;
  const cloud = {
    playbookDir: playbooks, builtinDir: builtin,
    need() { if (!token) throw new AccountApiError(401, "signed_out", "Sign in to OpenSkydive first."); return token; },
  };
  const svc = createServer((req, res) => accountRoute(req, res, new URL(req.url, "http://x"), { account: {}, cloud }));
  await new Promise((r) => svc.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${svc.address().port}`;
  try {
    assert.equal((await fetch(`${base}/account/skills`)).status, 401);
    assert.equal((await fetch(`${base}/account/skills/local%3Afilm`)).status, 401);
    token = "t";
    assert.equal((await (await fetch(`${base}/account/skills`)).json()).skills.length, 4);
    assert.equal((await (await fetch(`${base}/account/skills/synced%3Amail`)).json()).body, "Use a warm tone.");
    assert.equal((await fetch(`${base}/account/skills/local%3Anope`)).status, 404);
  } finally { svc.close(); }
});
