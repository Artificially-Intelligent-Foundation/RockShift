import { test } from 'node:test';
import assert from 'node:assert/strict';
import { toPlan } from '../src/agent/tools.js';
import { Engine } from '../src/engine.js';
import { AgentRun } from '../src/agent/loop.js';
import { actionReview } from '../src/agent/action-review.js';

test('click button reaches the executor and invalid buttons fail', async () => {
  const plan = toPlan('click', { app: 'Calculator', element: 3, button: 'right' });
  assert.equal(plan.plan.steps[0].button, 'right');
  let received;
  const engine = new Engine({ click: async (...args) => { received = args; } });
  await engine.act('Calculator', plan.plan.steps[0], null, { target: async (target) => target });
  assert.equal(received[2].button, 'right');
  assert.match(toPlan('click', { app: 'Calculator', element: 3, button: 'middle' }).error, /button/);
});

test('drag becomes an ordered native action and rejects malformed points', async () => {
  const plan = toPlan('drag', { app: 'Finder', from: [12, 34], to: [100, 120], modifiers: ['shift'] });
  let received;
  const engine = new Engine({ drag: async (...args) => { received = args; } });
  await engine.act('Finder', plan.plan.steps[0], null);
  assert.deepEqual(received, ['Finder', [12, 34], [100, 120], { modifiers: ['shift'] }]);
  assert.match(toPlan('drag', { app: 'Finder', from: [1], to: [2, 3] }).error, /from and to/);
  assert.match(toPlan('drag', { app: 'Finder', from: [1, 2], to: [3, 4], modifiers: ['unknown'] }).error, /modifiers/);
  assert.equal(actionReview('drag', { app: 'Finder' }, { instructions: ['move the file to trash'] }), 'confirm');
  assert.equal(actionReview('drag', { app: 'Finder' }, { instructions: ['move the icon'] }), 'allow');
});

test('a drag without a screenshot is refused before execution', async () => {
  const run = new AgentRun({ id: 'r', instruction: 'move', brain: {}, rt: {}, emit() {} });
  const call = { function: { name: 'drag', arguments: JSON.stringify({ app: 'Finder', from: [1, 2], to: [3, 4] }) } };
  const result = await run.exec(call, new AbortController().signal);
  assert.match(result.text, /observe.*screenshot/);
});

test('annotations validate geometry and menu selections require both names', () => {
  assert.equal(toPlan('annotate_screen', { shape: 'box', x: 3, y: 4, width: 100, height: 80 }).annotation.shape, 'box');
  assert.ok(toPlan('annotate_screen', { shape: 'circle', x: 0, y: 0, width: Infinity, height: 10 }).error);
  assert.deepEqual(toPlan('select_menu', { app: 'Calculator', menu: 'View', item: 'Basic' }).menu, { app: 'Calculator', menu: 'View', item: 'Basic' });
  assert.ok(toPlan('select_menu', { app: 'Calculator', menu: 'View' }).error);
});
