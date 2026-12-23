import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, listSkills, readSkill } from "../src/agent/skill-index.js";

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
