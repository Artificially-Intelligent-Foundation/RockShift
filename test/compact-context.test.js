import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Thread } from '../src/agent/thread.js';
import { compactContext } from '../src/agent/compact-context.js';

function fixture() {
  const t = new Thread();
  t.push({ role: 'user', content: 'Keep the exact value 1234. ' + 'x'.repeat(1000) });
  t.push({ role: 'assistant', content: '', tool_calls: [{ id: 'a', type: 'function', function: { name: 'observe', arguments: '{}' } }] });
  t.push({ role: 'tool', tool_call_id: 'a', content: 'Value: 1234' });
  t.push({ role: 'assistant', content: '', tool_calls: [{ id: 'b', type: 'function', function: { name: 'click', arguments: '{}' } }] });
  t.push({ role: 'tool', tool_call_id: 'b', content: 'Clicked' });
  return t;
}

test('summarizes old history and keeps the latest complete tool exchange', async () => {
  const t = fixture();
  const brain = { async turn(req) { assert.match(req.messages[1].content, /1234/); return { text: 'Goal and instructions: keep value 1234.\nRemaining work and next step: continue.' }; } };
  assert.equal(await compactContext(t, brain, '', { context: 100 }, new AbortController().signal), true);
  assert.equal(t.observedUntil, 3);
  assert.match(t.memoryBlock(), /1234/);
  assert.deepEqual(t.project('').slice(-2).map(x => x.role), ['assistant', 'tool']);
});

test('a failed or empty summary does not discard history', async () => {
  const t = fixture();
  assert.equal(await compactContext(t, { async turn() { return { text: '' }; } }, '', { context: 100 }), false);
  assert.equal(t.observedUntil, 0);
});
