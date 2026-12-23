import { test } from 'node:test';
import assert from 'node:assert/strict';
import { helperPermissions } from '../src/http.js';

test('permission status comes from the control helper', async () => {
  const client = { async call(op) { assert.equal(op, 'health'); return { accessibility: true, screenRecording: false }; } };
  assert.deepEqual(await helperPermissions(client), { available: true, accessibility: true, screenRecording: false });
  assert.deepEqual(await helperPermissions({ async call() { throw new Error('offline'); } }), { available: false });
  assert.deepEqual(await helperPermissions(null), { available: false });
});
