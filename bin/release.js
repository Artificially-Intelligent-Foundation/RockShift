#!/usr/bin/env node
// OpenSkydive releases (docs/releasing.md). A release is published only after a person confirms it.
//   node bin/release.js status [--json]        shipped commits since the last v* tag, next version, candidate
//   node bin/release.js prepare [--notes-only]  notarized candidate of origin/main from a fresh clone (no push)
//   node bin/release.js publish --version X --yes   version commit, tag vX and the GitHub release with the zip
//   node bin/release.js discard                drop the ready candidate
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { discard, prepare, publish, status } from "../src/release/run.js";

const repo = join(dirname(fileURLToPath(import.meta.url)), "..");
const [command, ...args] = process.argv.slice(2);
const flag = (name) => args.includes(name);
const value = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : undefined; };
const print = (v) => console.log(JSON.stringify(v, null, flag("--json") ? 0 : 2));

try {
  if (command === "status") {
    const s = status(repo);
    print({ ...s, commits: s.commits.map((c) => ({ sha: c.sha.slice(0, 10), subject: c.subject })) });
  } else if (command === "prepare") {
    print(prepare(repo, { notesOnly: flag("--notes-only") }));
  } else if (command === "publish") {
    const version = value("--version");
    if (!version || !flag("--yes")) throw new Error("publish needs --version <x.y.z> and --yes (a person confirmed this release)");
    print(publish(repo, version));
  } else if (command === "discard") {
    print(discard());
  } else {
    console.error("usage: node bin/release.js status [--json] | prepare [--notes-only] | publish --version X --yes | discard");
    process.exit(2);
  }
} catch (error) {
  console.error(`release: ${error.message}`);
  process.exit(1);
}
