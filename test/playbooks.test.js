import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { loadPlaybooks, matchPlaybooks, parsePlaybook, withPlaybooks } from "../src/agent/playbooks.js";

const FILM = "---\ntriggers: 昨天的视频, 昨天的片子，Yesterday's film\n---\nOpen the draft 排练; voice at 0.333 s.\n";

test("a playbook's triggers come from its header, its body is the rest", () => {
  const b = parsePlaybook("film", FILM);
  assert.deepEqual(b.triggers, ["昨天的视频", "昨天的片子", "Yesterday's film"]);
  assert.equal(b.body, "Open the draft 排练; voice at 0.333 s.");
  assert.deepEqual(parsePlaybook("bare", "no header").triggers, []);
});

test("an instruction that names a trigger gets the playbook appended, others are unchanged", () => {
  const books = [parsePlaybook("film", FILM)];
  assert.equal(matchPlaybooks("请打开我昨天的视频", books).length, 1);
  assert.equal(matchPlaybooks("recut YESTERDAY'S FILM", books).length, 1);
  assert.equal(withPlaybooks("打开计算器", books), "打开计算器");
  assert.match(withPlaybooks("用剪映剪一遍昨天的片子", books), /^用剪映剪一遍昨天的片子\n\n\[Playbook "film": the user's own notes for this task\]\nOpen the draft/);
});

test("playbooks load from a folder; a missing folder means none", () => {
  const dir = mkdtempSync(join(tmpdir(), "osd-pb-"));
  writeFileSync(join(dir, "film.md"), FILM);
  writeFileSync(join(dir, "notes.txt"), "ignored");
  assert.deepEqual(loadPlaybooks(dir).map((b) => b.name), ["film"]);
  assert.deepEqual(loadPlaybooks(join(dir, "missing")), []);
});
