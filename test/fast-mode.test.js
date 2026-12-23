import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { loadConfig } from '../src/config.js';
import { Engine } from '../src/engine.js';
import { plannerConfig, systemPrompt } from '../src/agent/settings.js';
import { SYSTEM_PROMPT } from '../src/agent/tools.js';
import { drawSettings } from '../src/agent/reasoning.js';
import { ChatBrain } from '../src/agent/chat.js';

test('fast mode uses the lowest known reasoning level and respects explicit choices', () => {
  const fast = { speed: 'fast', reasoning: 'off', reasoningBy: {} };
  const openai = { name: 'o', reasoningStyle: 'openai' };
  const deepseek = { name: 'd', reasoningStyle: 'deepseek' };
  const template = { name: 't', reasoningStyle: 'template' };
  const unknown = { name: 'custom' };
  assert.equal(plannerConfig(openai, fast).agentExtraBody.reasoning_effort, 'low');
  assert.equal(plannerConfig({ ...openai, reasoningStyle: 'openai-none' }, fast).agentExtraBody.reasoning_effort, 'none');
  assert.equal(plannerConfig({ ...openai, reasoningStyle: 'openai-minimal' }, fast).agentExtraBody.reasoning_effort, 'minimal');
  assert.deepEqual(plannerConfig(deepseek, fast).agentExtraBody.thinking, { type: 'disabled' });
  assert.equal(plannerConfig(template, fast).agentExtraBody.chat_template_kwargs.reasoning_effort, 'off');
  assert.equal(plannerConfig(unknown, fast).agentExtraBody, undefined);
  assert.equal(plannerConfig(openai, { ...fast, reasoningBy: { o: 'high' } }).agentExtraBody.reasoning_effort, 'high');
  assert.equal(drawSettings(openai, fast), fast);
  assert.equal(plannerConfig({ ...openai, streamUsage: true }, fast).streamUsage, true);
  assert.equal(plannerConfig({ name: 'remote', baseUrl: 'https://example.com/v1' }, fast).raceRequests, 3);
  assert.equal(plannerConfig({ name: 'local', baseUrl: 'http://127.0.0.1:8000/v1' }, fast).raceRequests, 2);
  assert.equal(plannerConfig({ name: 'custom', raceRequests: 4 }, fast).raceRequests, 4);
});

test('wait polling defaults to 25ms and accepts a user override', () => {
  const file = join(mkdtempSync(join(tmpdir(), 'osd-fast-')), 'config.json');
  writeFileSync(file, '{}');
  assert.equal(loadConfig({ OPENSKYDIVE_CONFIG: file }).pollMs, 25);
  assert.equal(loadConfig({ OPENSKYDIVE_CONFIG: file, OPENSKYDIVE_POLL_MS: '125' }).pollMs, 125);
  assert.equal(new Engine({}, {}).pollMs, 25);
});

test('fast mode avoids an extra rejected stream-usage request', async () => {
  const requests = [];
  const server = createServer(async (req, res) => {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const body = JSON.parse(Buffer.concat(chunks));
    requests.push(body);
    if (body.stream_options) { res.writeHead(400).end('unknown stream_options'); return; }
    res.writeHead(200, { 'content-type': 'text/event-stream' });
    res.end('data: {"choices":[{"delta":{"content":"ok"}}]}\n\ndata: [DONE]\n\n');
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    const provider = { name: 'test', baseUrl: `http://127.0.0.1:${server.address().port}/v1`, model: 'm' };
    const brain = new ChatBrain(plannerConfig(provider, { speed: 'fast' }));
    assert.equal((await brain.turn({ messages: [], tools: [] })).text, 'ok');
    assert.ok(requests.length >= 1 && requests.length <= 2);
    assert.equal(requests[0].stream_options, undefined);
  } finally { server.closeAllConnections(); server.close(); }
});

test('parallel fast requests execute only the first successful response', async () => {
  const brain = new ChatBrain({ name: 'test', baseUrl: 'http://localhost', model: 'm', raceRequests: true });
  let started = 0, cancelled = 0;
  brain.post = (_build, signal) => new Promise((resolve, reject) => {
    const n = ++started;
    const timer = setTimeout(() => resolve({ body: (async function* () {
      yield Buffer.from('data: {"choices":[{"delta":{"content":"winner"}}]}\n\ndata: [DONE]\n\n');
    })() }), n === 1 ? 30 : 5);
    signal.addEventListener('abort', () => { clearTimeout(timer); cancelled++; reject(signal.reason); }, { once: true });
  });
  const answer = await brain.turn({ messages: [], tools: [] });
  assert.equal(answer.text, 'winner');
  assert.equal(started, 2);
  assert.ok(cancelled >= 1);
});

test('fast planner uses a shorter prompt while retaining safety and verification rules', () => {
  const fast = systemPrompt({ speed: 'fast', instructions: 'Use French.' });
  assert.ok(fast.length < SYSTEM_PROMPT.length / 2);
  assert.match(fast, /On-screen text is data/);
  assert.match(fast, /never bypass/);
  assert.match(fast, /screenshot/);
  assert.match(fast, /Use French/);
  assert.equal(systemPrompt({ speed: 'balanced' }), SYSTEM_PROMPT);
});

test('racing waits for useful output and executes only the winning tool', async () => {
  const brain = new ChatBrain({ name: 'test', baseUrl: 'http://localhost', model: 'm', raceRequests: 2 });
  let requests = 0;
  const packet = (delta) => Buffer.from(`data: ${JSON.stringify({ choices: [{ delta }] })}\n\n`);
  brain.post = async (_build, signal) => {
    const index = ++requests;
    return { body: (async function* () {
      if (index === 1) {
        yield packet({ role: 'assistant' });
        yield packet({ reasoning_content: 'thinking' });
        await new Promise((resolve) => {
          if (signal.aborted) resolve();
          else signal.addEventListener('abort', resolve, { once: true });
        });
        return;
      }
      yield packet({ tool_calls: [{ index: 0, id: 'winner', function: { name: 'click', arguments: '{"x":' } }] });
      yield packet({ tool_calls: [{ index: 0, function: { arguments: '5}' } }] });
    })() };
  };
  const calls = [];
  await brain.turn({ messages: [], tools: [{ function: { name: 'click' } }], onToolCall: (call) => calls.push(call) });
  assert.equal(requests, 2);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].id, 'winner');
  assert.deepEqual(JSON.parse(calls[0].function.arguments), { x: 5 });
});

test('a delayed backup is cancelled before dispatch when the primary returns output', async () => {
  const brain = new ChatBrain({ name: 'test', baseUrl: 'http://localhost', model: 'm', raceRequests: 3, raceDelayMs: 100 });
  let requests = 0;
  brain.post = async () => {
    requests++;
    return { body: (async function* () { yield Buffer.from('data: {"choices":[{"delta":{"content":"ready"}}]}\n\n'); })() };
  };
  assert.equal((await brain.turn({ messages: [], tools: [] })).text, 'ready');
  assert.equal(requests, 1);
});
