import { test } from "node:test";
import assert from "node:assert/strict";
import { addEntry, entry, HEADER } from "../src/release/changelog.js";

const NOTES = "# OpenSkydive v0.2.0\n\n## What's New\n\n- **Voice:** hold Fn.\n\n## Fixed\n\n- bar (#1)\n\n## Install\n\nDownload it.\n";

test("an entry drops the title and install section and nests the headings", () => {
  const e = entry("0.2.0", "2026-12-19", NOTES, "https://github.com/x/y");
  assert.match(e, /^## \[v0\.2\.0\]\(https:\/\/github\.com\/x\/y\/releases\/tag\/v0\.2\.0\) - 2026-12-19\n\n### What's New/);
  assert.match(e, /### Fixed\n\n- bar \(#1\)\n$/);
  assert.doesNotMatch(e, /Install|Download|# OpenSkydive/);
});

test("entries go newest first under the header, once per version", () => {
  const one = addEntry("", "0.1.9", "2026-12-18", "# t\n\n## Fixed\n\n- old\n", "u");
  assert.ok(one.startsWith(HEADER));
  const two = addEntry(one, "0.2.0", "2026-12-19", NOTES, "u");
  assert.ok(two.indexOf("[v0.2.0]") < two.indexOf("[v0.1.9]"));
  assert.ok(two.startsWith(HEADER));
  assert.equal(addEntry(two, "0.2.0", "2026-12-20", NOTES, "u"), two);
});
