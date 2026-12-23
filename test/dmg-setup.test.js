import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, copyFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

test('disk image specification includes the installer and helper support', { skip: process.platform !== 'darwin' }, () => {
  const spec = JSON.parse(execFileSync(process.execPath, ['app/dmg-spec.js', '/tmp/RockShift.app', '/tmp/Install RockShift.command', '/tmp/.RockShift Support'], { encoding: 'utf8' }));
  assert.equal(spec.title, 'RockShift');
  assert.ok(spec.contents.some(item => item.path === '/tmp/Install RockShift.command'));
  assert.ok(spec.contents.some(item => item.path === '/tmp/.RockShift Support'));
  assert.ok(spec.contents.some(item => item.type === 'link' && item.path === '/Applications'));
});

test('installer fails without its bundled app and helper before requesting privileges', { skip: process.platform !== 'darwin' }, () => {
  const dir = mkdtempSync(join(tmpdir(), 'rockshift-setup-test-'));
  try {
    const script = join(dir, 'Install RockShift.command');
    copyFileSync(resolve('app/Install RockShift.command'), script);
    const result = spawnSync('/bin/zsh', [script, '--check'], { encoding: 'utf8' });
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /Open this installer from the RockShift disk image/);
  } finally { rmSync(dir, { recursive: true, force: true }); }
});
