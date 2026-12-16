// Playbooks: the user's own notes for a recurring task, sent to the deciding agent with the
// instruction that names it. The deciding agent (a lean Claude Code session, Antigravity or the
// built-in planner) reads no files, so what only the user knows ("yesterday's film" is this 剪映
// draft, each clip starts at these times) reaches it this way.
// A playbook is a Markdown file in the playbooks folder beside config.json
// (~/.config/openskydive/playbooks/*.md on macOS; OPENSKYDIVE_PLAYBOOKS overrides the folder).
// Its first lines name the words that bring it in:
//   ---
//   triggers: 昨天的视频, 昨天的片子
//   ---
//   <the notes>
// An instruction that contains a trigger (letter case ignored) gets the playbook's text appended.
// Files are read on each instruction, so an edit applies to the next one without a restart.
import { readdirSync, readFileSync } from "node:fs";
import { basename, dirname, join } from "node:path";
import { platform } from "../platform/index.js";

const MAX_CHARS = 8000; // per playbook: notes, not a manual

export function playbookDir(env = process.env) {
  return env.OPENSKYDIVE_PLAYBOOKS || join(dirname(platform.configFile(env)), "playbooks");
}

// {name, triggers, body} of one playbook file's text.
export function parsePlaybook(name, text) {
  const m = /^---\s*\n([\s\S]*?)\n---\s*\n?/.exec(text);
  const head = m ? m[1] : "";
  const line = /^triggers:\s*(.+)$/m.exec(head);
  const triggers = line ? line[1].split(/[,，、]/).map((t) => t.trim()).filter(Boolean) : [];
  return { name, triggers, body: (m ? text.slice(m[0].length) : text).trim().slice(0, MAX_CHARS) };
}

export function loadPlaybooks(dir = playbookDir()) {
  let files = [];
  try { files = readdirSync(dir).filter((f) => f.endsWith(".md")).sort(); } catch { return []; }
  const out = [];
  for (const f of files) {
    try { out.push(parsePlaybook(basename(f, ".md"), readFileSync(join(dir, f), "utf8"))); } catch { /* unreadable: skipped */ }
  }
  return out;
}

// The playbooks whose triggers appear in text.
export function matchPlaybooks(text, books = loadPlaybooks()) {
  const t = String(text ?? "").toLowerCase();
  return books.filter((b) => b.body && b.triggers.some((w) => t.includes(w.toLowerCase())));
}

export function withPlaybooks(text, books) {
  const hit = matchPlaybooks(text, books);
  if (!hit.length) return text;
  return `${text}\n\n${hit.map((b) => `[Playbook "${b.name}": the user's own notes for this task]\n${b.body}`).join("\n\n")}`;
}
