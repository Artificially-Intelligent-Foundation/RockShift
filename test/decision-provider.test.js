import { test } from 'node:test';
import assert from 'node:assert/strict';
import { decisionConfig, decisionReview } from '../src/agent/decision.js';
import { Tasks } from '../src/agent/tasks.js';

test('provider presets and custom endpoint are explicit and reject unsafe URLs', () => {
  assert.equal(decisionConfig({ enabled: true, provider: 'typesafe' }).url, 'https://api.typesafe.ai/v1/systemone');
  assert.equal(decisionConfig({ enabled: true, provider: 'liquid' }).url, 'https://api.liquid.ai/decisions/v1/systemone');
  assert.equal(decisionConfig({ enabled: true, provider: 'custom', url: 'http://127.0.0.1:1234/decide', model: 'x' }).model, 'x');
  assert.throws(() => decisionConfig({ enabled: true, provider: 'custom', url: 'http://example.com/', model: 'x' }));
  assert.throws(() => decisionConfig({ enabled: true, provider: 'custom', url: 'https://user:pass@example.com/', model: 'x' }));
});

test('sends bounded metadata only and validates the decision', async () => {
  const cfg = decisionConfig({ enabled: true });
  const fetcher = async (url, options) => {
    const body = JSON.parse(options.body);
    assert.deepEqual(body.state, { user_request: 'open app', action: 'type_text', app: 'Notes' });
    assert.equal(options.redirect, 'error');
    assert.deepEqual(Object.keys(body.questions), ['review', 'external_effect', 'destructive_effect']);
    return { ok: true, json: async () => ({ answers: {
      review: { type: 'noul', noul: 0.1 }, external_effect: { type: 'noul', noul: 0.8 }, destructive_effect: { type: 'noul', noul: 0.2 },
    } }) };
  };
  assert.deepEqual(await decisionReview(cfg, { instruction: 'open app', name: 'type_text', app: 'Notes', text: 'secret' }, { env: { TYPESAFE_API_KEY: 'key' }, fetcher }), { review: true, reason: 'decision', probability: 0.8, checks: 3 });
  assert.equal((await decisionReview(cfg, {}, { env: {}, fetcher })).review, true);
  assert.equal((await decisionReview(cfg, {}, { env: { TYPESAFE_API_KEY: 'key' }, fetcher: async () => ({ ok: true, json: async () => ({}) }) })).review, true);
});

test('existing approvals are never waived and aborted requests do not hang', async () => {
  const tasks = new Tasks({});
  const controller = new AbortController();
  controller.abort();
  const run = { latest: new Map(), emit() { throw new Error('should not emit'); } };
  const info = { apps: ['Notes'], approve: 'acts' };
  assert.equal(await tasks.gate(run, info, 'click', { app: 'Notes' }, controller.signal), 'the task was stopped');
  assert.match(await tasks.gate(run, info, 'click', { app: 'Mail' }), /only use/);
});

test('a flagged external action waits for an explicit approval and denial blocks it', async () => {
  const tasks = new Tasks({});
  const info = { instruction: 'send a message', apps: ['Mail'], approve: 'none', approvalSeconds: 5, pending: new Map(), decision: { invalid: true } };
  const run = { latest: new Map(), emit(event) { this.event = event; } };
  tasks.info.set('run', info);
  const pending = tasks.gate(run, info, 'click', { app: 'Mail' });
  await Promise.resolve();
  assert.ok(run.event.approval_id);
  tasks.approve({ run_id: 'run', approval_id: run.event.approval_id, allow: false });
  assert.match(await pending, /not run/);
  assert.equal(info.pending.size, 0);
});
