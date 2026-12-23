import { test } from 'node:test';
import assert from 'node:assert/strict';
import { toPlan } from '../src/agent/tools.js';
import { AgentRun } from '../src/agent/loop.js';
import { Engine } from '../src/engine.js';
import { ScriptBrain, tc } from './fake-brain.js';

test('Fast mode limits each wait while other modes retain explicit longer waits', () => {
  const args = { app: 'Game', contains: 'Your turn', timeout_ms: 20000 };
  assert.equal(toPlan('wait_for', args, { fast: true }).plan.timeout_ms, 2000);
  assert.equal(toPlan('wait_for', { ...args, timeout_ms: 350 }, { fast: true }).plan.timeout_ms, 350);
  assert.equal(toPlan('wait_for', args).plan.timeout_ms, 20000);
  assert.equal(toPlan('wait_for', { app: 'Game', contains: 'Ready' }, { fast: true }).plan.timeout_ms, 2000);
});

test('a slow vision request is cancelled when the wait deadline expires', async () => {
  let aborted = false;
  const engine = new Engine({ frame: async () => Buffer.from('frame') }, { check: (_frame, _question, { signal }) => new Promise(() => { signal.addEventListener('abort', () => { aborted = true; }); }) });
  const keepAlive = setTimeout(() => {}, 500);
  try {
    await assert.rejects(engine.until('Game', { vision: 'Is it ready?' }, null, 50), /not met in 50 ms/);
    assert.equal(aborted, true);
  } finally { clearTimeout(keepAlive); }
});

test('an unmet wait blocks later same-app actions in the batch and reports pending', async () => {
  const calls = [tc('w', 'wait_for', { app: 'Game', contains: 'Your turn' }), tc('k', 'press_key', { app: 'Game', key: 'Return' })];
  const brain = new ScriptBrain([{ calls }, { text: 'Waiting.' }]);
  const plans = [];
  const rt = { run: (fn) => fn(), log() {}, engine: { x: {}, plan: async (p) => { plans.push(p); return { ok: false, events: [], failed: { error: 'condition "Your turn" not met in 2000 ms (10 polls)' } }; } } };
  const run = new AgentRun({ id: 'wait', instruction: 'play', brain, rt, emit() {}, fast: true, verify: false });
  const result = await run.start();
  assert.equal(result.ok, true);
  assert.equal(plans.length, 1);
  assert.equal(plans[0].timeout_ms, 2000);
  const messages = brain.requests[1].messages.filter((m) => m.role === 'tool');
  assert.match(messages[0].content, /^pending:.*not met/);
  assert.match(messages[1].content, /preceding wait condition was not met/);
});

test('a met wait allows the next action in the same app', async () => {
  const calls = [tc('w', 'wait_for', { app: 'Game', contains: 'Your turn' }), tc('k', 'press_key', { app: 'Game', key: 'Return' })];
  const brain = new ScriptBrain([{ calls }, { text: 'Done.' }]);
  const plans = [];
  const rt = { run: (fn) => fn(), log() {}, engine: { x: {}, plan: async (p) => { plans.push(p); return { ok: true, events: [{ note: p.until ? 'held after 1 poll(s)' : 'pressed' }] }; } } };
  const run = new AgentRun({ id: 'wait-ok', instruction: 'play', brain, rt, emit() {}, fast: true, verify: false });
  await run.start();
  assert.equal(plans.length, 2);
  assert.equal(plans[1].steps[0].key, 'Return');
});

test('after an unmet wait, observation runs but later actions still wait for a new turn', async () => {
  const calls = [tc('w', 'wait_for', { app: 'Game', contains: 'Ready' }), tc('o', 'observe', { app: 'Game' }), tc('k', 'press_key', { app: 'Game', key: 'Return' })];
  const brain = new ScriptBrain([{ calls }, { text: 'Waiting.' }]);
  const plans = [];
  let observations = 0;
  const rt = { run: (fn) => fn(), log() {}, engine: { x: { ax: async () => { observations++; return '0 window Game\n1 button Start'; } }, plan: async (p) => { plans.push(p); return { ok: false, events: [], failed: { error: 'condition "Ready" not met in 2000 ms (3 polls)' } }; } } };
  const run = new AgentRun({ id: 'wait-observe', instruction: 'play', brain, rt, emit() {}, fast: true, verify: false });
  await run.start();
  assert.equal(observations, 1);
  assert.equal(plans.length, 1);
  const messages = brain.requests[1].messages.filter((m) => m.role === 'tool');
  assert.match(messages[1].content, /^ok: state/);
  assert.match(messages[2].content, /preceding wait condition/);
});
