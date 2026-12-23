import { test } from 'node:test';
import assert from 'node:assert/strict';
import { plannerName } from '../src/agent/planner-pick.js';
import { CloudFallback } from '../src/agent/fallback.js';

test('configured provider wins over hosted account and live provider wins when selected', () => {
  const cfg = { provider: { name: 'custom', baseUrl: 'https://example.com/v1', model: 'custom-model' }, providers: [{ name: 'custom' }, { name: 'my-live', realtime: 'gemini-live' }] };
  const rt = { cfg, account: { token: 'x', hostedProvider: () => 'openskydive-cloud' } };
  assert.equal(plannerName(rt), 'custom');
  assert.equal(plannerName(rt, { realtime: true, provider: 'my-live' }), 'my-live');
});

test('planner failure never switches to a hosted provider', () => {
  let built = false;
  const fallback = new CloudFallback({ provider: { name: 'custom', model: 'custom' }, providers: [{ name: 'openskydive-cloud' }], build: () => { built = true; } });
  const run = { rt: {}, status() {}, emit() {} };
  assert.equal(fallback.take(new Error('HTTP 500'), run), false);
  assert.equal(run.code, 'model_failed');
  assert.equal(built, false);
});
