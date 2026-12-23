import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Approvals } from '../src/agent/approvals.js';

test('input requires a matching explicit approval; reads pass', async () => {
  const approvals = new Approvals();
  const run = { id: 'r', latest: new Map([['Notes', '2 button Delete']]), emit(e) { this.event = e; } };
  assert.equal(await approvals.gate(run, 'observe', { app: 'Notes' }), null);
  const pending = approvals.gate(run, 'click', { app: 'Notes', element: 2 });
  assert.equal(run.event.target, '2 button Delete');
  assert.equal(approvals.answer({ run_id: 'other', approval_id: run.event.approval_id, allow: true }), null);
  assert.equal(approvals.list('r').length, 1);
  approvals.answer({ run_id: 'r', approval_id: run.event.approval_id, allow: true });
  assert.equal(await pending, null);
  assert.equal(approvals.list('r').length, 0);
});

test('approval carries a short cleaned model description without changing the target', async () => {
  const approvals = new Approvals();
  const run = { id: 'r', latest: new Map([['Mail', '2 button Send']]), emit(event) { this.event = event; } };
  const pending = approvals.gate(run, 'click', { app: 'Mail', element: 2, approval_summary: 'Send the email\n to Alex\u202e' });
  assert.equal(run.event.summary, 'Send the email to Alex');
  assert.equal(run.event.target, '2 button Send');
  approvals.answer({ run_id: 'r', approval_id: run.event.approval_id, allow: false });
  assert.match(await pending, /not approved/);
});

test('denial, timeout and cancellation prevent input', async () => {
  const approvals = new Approvals({ timeoutMs: 15 });
  const run = { id: 'r', emit(e) { this.event = e; } };
  let pending = approvals.gate(run, 'type_text', { app: 'Notes', text: 'hello' });
  assert.equal(run.event.target, 'hello');
  approvals.answer({ run_id: 'r', approval_id: run.event.approval_id, allow: false });
  assert.match(await pending, /not approved/);
  pending = approvals.gate(run, 'click', { app: 'Notes' });
  assert.match(await pending, /not approved/);
  const ctl = new AbortController();
  pending = approvals.gate(run, 'click', { app: 'Notes' }, ctl.signal);
  ctl.abort();
  assert.match(await pending, /not approved/);
  assert.equal(approvals.list('r').length, 0);
});
