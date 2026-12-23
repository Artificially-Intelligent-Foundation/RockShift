import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { connectWebSocket } from '../src/voice/ws.js';
import { voiceUpgrade } from '../src/voice/routes.js';

test('a retired voice provider fails without opening a local or remote voice stream', async () => {
  let opens = 0;
  const server = createServer();
  server.on('upgrade', (req, socket) => voiceUpgrade(req, socket, new URL(req.url, 'http://local'), { open() { opens++; } }));
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    const ws = await connectWebSocket(`ws://127.0.0.1:${server.address().port}/voice/stream?model=mars`);
    const result = await new Promise((resolve) => { ws.on('message', (message) => resolve(JSON.parse(message))); });
    assert.equal(result.error, 'This voice provider is no longer available.');
    assert.equal(opens, 0);
  } finally { server.closeAllConnections(); server.close(); }
});
