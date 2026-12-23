import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { ChatBrain } from '../src/agent/chat.js';
import { retryStatus } from '../src/agent/receipts.js';

test('retry status reports a delay or provider change', () => {
  assert.deepEqual(retryStatus({ wait_ms: 2400 }), ['retrying', '2 s']);
  assert.deepEqual(retryStatus({ switched_to: 'backup' }), ['switching', 'backup']);
});

test('custom model requests do not include hosted account receipt fields', async () => {
  let url, receipt;
  const server = createServer((req, res) => {
    url = req.url;
    receipt = req.headers['x-openskydive-call'];
    req.resume();
    res.writeHead(200, { 'content-type': 'text/event-stream' });
    res.end('data: {"choices":[{"delta":{"content":"ok"}}]}\n\ndata: [DONE]\n\n');
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    const brain = new ChatBrain({ name: 'custom', baseUrl: `http://127.0.0.1:${server.address().port}/v1`, model: 'm' });
    assert.equal((await brain.turn({ messages: [], tools: [] })).text, 'ok');
    assert.equal(url, '/v1/chat/completions');
    assert.equal(receipt, undefined);
  } finally { server.closeAllConnections(); server.close(); }
});
