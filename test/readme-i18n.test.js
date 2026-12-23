import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const files = ['README.md', 'README.zh-CN.md', 'README.zh-TW.md'];
const read = (file) => readFileSync(join(root, file), 'utf8');
const links = (text) => [...text.matchAll(/\]\(([^)\s#]+)(?:#[^)]*)?\)/g)].map((m) => m[1]).filter((link) => !/^(?:https?:|mailto:)/.test(link));

describe('README translations', () => {
  const texts = Object.fromEntries(files.map((file) => [file, read(file)]));
  it('links the other languages and preserves section structure', () => {
    const sections = (text) => (text.match(/^## /gm) ?? []).length;
    for (const file of files) {
      for (const other of files.filter((f) => f !== file)) assert.ok(links(texts[file]).includes(other), `${file} lacks ${other}`);
      assert.equal(sections(texts[file]), sections(texts['README.md']));
    }
  });
  it('resolves relative links and shares the same setup references', () => {
    const expected = links(texts['README.md']).filter((link) => !files.includes(link));
    for (const file of files) {
      const refs = links(texts[file]);
      for (const ref of refs) assert.ok(existsSync(resolve(root, ref)), `${file}: missing ${ref}`);
      for (const ref of expected) assert.ok(refs.includes(ref), `${file}: missing ${ref}`);
    }
  });
  it('does not include private paths or obsolete hosted model promotion', () => {
    for (const file of files) assert.doesNotMatch(texts[file], /\/Users\/|\/Volumes\/|Mars-CRM-Agent|mars-crm-public-media/i);
  });
});
