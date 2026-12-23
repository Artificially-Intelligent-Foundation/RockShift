import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { Runtime } from '../src/tools.js';

test('the runtime does not create an activity log or trace directory', () => {
  const dir = mkdtempSync(join(tmpdir(), 'rockshift-privacy-'));
  try {
    const rt = new Runtime({ provider: {}, providers: [], executor: {}, logDir: dir, pollMs: 10 }, { executor: {}, vision: {} });
    rt.log('a user action');
    assert.deepEqual(readdirSync(dir), []);
  } finally { rmSync(dir, { recursive: true, force: true }); }
});
