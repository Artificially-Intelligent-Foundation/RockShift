import { test } from 'node:test';
import assert from 'node:assert/strict';
import { AgentRun, emptyRetryDelay } from '../src/agent/loop.js';
import { ChatBrain } from '../src/agent/chat.js';

test('empty answers use increasing delays capped at 30 seconds', () => {
  assert.deepEqual([0, 1, 2, 3, 4, 5, 20].map(emptyRetryDelay), [1000, 2000, 4000, 8000, 16000, 30000, 30000]);
});

test('an empty answer retries and a later answer finishes the run', async () => {
  let calls = 0;
  const brain = { async turn() { return { text: ++calls === 1 ? '' : 'Done.', ms: 1 }; } };
  const run = new AgentRun({ id: 'empty', instruction: 'work', brain, rt: { run: fn => fn(), log() {} }, emit() {}, verify: false });
  await run.start();
  assert.equal(calls, 2);
  assert.equal(run.result.text, 'Done.');
});

test('planner requests omit output token caps when unset', () => {
  const brain = new ChatBrain({ name: 'test', baseUrl: 'http://localhost', model: 'test', agentMaxTokens: 12, extraBody: { max_tokens: 5, max_completion_tokens: 6 } });
  const body = brain.bodyFor(brain.cfg, {});
  assert.equal(body.max_tokens, undefined);
  assert.equal(body.max_completion_tokens, undefined);
});

test('stop interrupts the backoff after an empty answer', async () => {
  let run;
  const brain = { async turn() { return { text: '', ms: 1 }; } };
  run = new AgentRun({ id: 'stop-empty', instruction: 'work', brain, rt: { run: fn => fn(), log() {} }, emit(event) { if (event.type === 'status' && event.phase === 'retrying') setTimeout(() => run.stop(), 10); }, verify: false });
  const timer = setTimeout(() => run.stop(), 50);
  try { await run.start(); } finally { clearTimeout(timer); }
  assert.equal(run.result.state, 'stopped');
});

test('planner uses the configured output limit', () => {
  const brain = new ChatBrain({ name: 'test', baseUrl: 'http://localhost', model: 'test', outputTokens: 4096 });
  assert.equal(brain.bodyFor(brain.cfg, {}).max_tokens, 4096);
});
