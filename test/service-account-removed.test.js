import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

test('service does not expose account endpoints', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'osd-service-'));
  const config = join(dir, 'config.json');
  writeFileSync(config, JSON.stringify({ traces: false }));
  const script = `import {serve} from './src/http.js'; const s=serve({port:0,tokensFile:${JSON.stringify(join(dir,'tokens.json'))}}); s.on('listening',()=>process.stdout.write('PORT='+s.address().port+'\\n'));`;
  const child = spawn(process.execPath, ['--input-type=module', '-e', script], { cwd: process.cwd(), env: { ...process.env, OPENSKYDIVE_CONFIG: config, OPENSKYDIVE_LOG_DIR: dir } });
  try {
    const port = await new Promise((resolve, reject) => {
      let output = '';
      const timer = setTimeout(() => reject(new Error('service did not start')), 5000);
      child.stdout.on('data', (data) => { output += data; const match = /PORT=(\d+)/.exec(output); if (match) { clearTimeout(timer); resolve(match[1]); } });
      child.once('exit', (code) => { clearTimeout(timer); reject(new Error(`service exited ${code}`)); });
    });
    assert.equal((await fetch(`http://127.0.0.1:${port}/health`)).status, 200);
    assert.equal((await fetch(`http://127.0.0.1:${port}/account`)).status, 404);
    assert.equal((await fetch(`http://127.0.0.1:${port}/account/callback`)).status, 404);
  } finally { child.kill('SIGTERM'); }
});
