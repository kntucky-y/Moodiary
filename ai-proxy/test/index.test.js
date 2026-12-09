import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import worker from '../src/index.js';

const ORIGIN = 'https://kntucky-y.github.io';
const env = { GROQ_API_KEY: 'test-key', ALLOWED_ORIGINS: `${ORIGIN},http://localhost:8080` };

let groqCalls;
let groqReply;
let linkStatus;
let ip = 0;

beforeEach(() => {
  groqCalls = [];
  groqReply = '';
  linkStatus = 200;
  // Stub the network: Groq answers with groqReply, link checks with linkStatus.
  globalThis.fetch = async (url, init = {}) => {
    if (String(url).startsWith('https://api.groq.com/')) {
      groqCalls.push(JSON.parse(init.body));
      return new Response(JSON.stringify({ choices: [{ message: { content: groqReply } }] }), {
        status: 200,
      });
    }
    return new Response(null, { status: linkStatus });
  };
});

// A fresh client IP per request keeps the rate limiter out of unrelated tests.
const call = (path, body, { origin = ORIGIN, method = 'POST', env: e = env, sameIp } = {}) =>
  worker.fetch(
    new Request(`https://proxy.example${path}`, {
      method,
      headers: {
        'Content-Type': 'application/json',
        'CF-Connecting-IP': sameIp ?? `10.0.0.${++ip}`,
        ...(origin ? { Origin: origin } : {}),
      },
      body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
    }),
    e,
  );

test('preflight is allowed only for listed origins', async () => {
  const ok = await call('/chat', undefined, { method: 'OPTIONS' });
  assert.equal(ok.status, 204);
  assert.equal(ok.headers.get('Access-Control-Allow-Origin'), ORIGIN);
  const denied = await call('/chat', undefined, { method: 'OPTIONS', origin: 'https://evil.example' });
  assert.equal(denied.status, 403);
});

test('rejects unknown origins, routes and missing keys', async () => {
  assert.equal((await call('/chat', { message: 'hi' }, { origin: 'https://evil.example' })).status, 403);
  assert.equal((await call('/chat', { message: 'hi' }, { origin: null })).status, 403);
  assert.equal((await call('/anything', { message: 'hi' })).status, 404);
  assert.equal((await call('/chat', { message: 'hi' }, { env: { ALLOWED_ORIGINS: ORIGIN } })).status, 503);
  assert.equal((await call('/chat', '{not json')).status, 400);
  assert.equal((await call('/chat', { message: '   ' })).status, 400);
  assert.equal(groqCalls.length, 0);
});

test('chat sends the persona, recent history and message to Groq', async () => {
  groqReply = '**Hey there!** That sounds lovely. What made it special? Extra sentence here.';
  const res = await call('/chat', {
    companionName: 'Zen',
    message: 'Had a calm walk today',
    history: [
      { role: 'user', text: 'hello' },
      { role: 'model', text: 'Hi, welcome back.' },
    ],
  });
  assert.equal(res.status, 200);
  const { reply } = await res.json();
  assert.equal(reply, 'Hey there! That sounds lovely.');
  const [sent] = groqCalls;
  assert.equal(sent.model, 'openai/gpt-oss-120b');
  assert.equal(sent.reasoning_effort, 'low');
  assert.equal(sent.include_reasoning, false);
  assert.equal(sent.max_tokens, 100 + 1024);
  assert.match(sent.messages[0].content, /^You are Zen/);
  assert.deepEqual(sent.messages.slice(1).map((m) => m.role), ['user', 'assistant', 'user']);
  assert.equal(sent.messages.at(-1).content, 'Had a calm walk today');
});

test('chat drops a second sentence that would not fit instead of cutting it', async () => {
  const first = 'Congratulations on the finish, let the quiet after a big push settle into something gentle and slow.';
  groqReply = `${first} How do you usually like to unwind and recharge once a long, demanding project finally wraps up and the evening is yours again?`;
  const { reply } = await (await call('/chat', { message: 'hi' })).json();
  assert.equal(reply, first);

  groqReply = `${'word '.repeat(60).trim()}.`;
  const clipped = (await (await call('/chat', { message: 'hi' })).json()).reply;
  assert.ok(clipped.endsWith('...'));
  assert.ok(clipped.length <= 220);
  assert.ok(clipped.split(' ').length <= 34);
});

test('reasoning options are sent only to GPT-OSS models', async () => {
  groqReply = 'Sounds good.';
  await call('/chat', { message: 'hi' }, { env: { ...env, GROQ_MODEL: 'qwen/qwen3.8-27b' } });
  const [sent] = groqCalls;
  assert.equal(sent.model, 'qwen/qwen3.8-27b');
  assert.equal(sent.max_tokens, 100);
  assert.equal('reasoning_effort' in sent, false);
  assert.equal('include_reasoning' in sent, false);
});

test('insights returns normalized tasks and a message', async () => {
  groqReply = JSON.stringify({
    aiMessage: 'You are trending up, nice work!',
    tasks: [
      { title: 'Take a walk', description: 'Ten minutes outside.', points: 50 },
      { title: 'Journal', description: 'Write three lines.', points: 'x' },
      { title: '', description: 'dropped' },
    ],
  });
  const res = await call('/insights', {
    last7: [5, 6, null, 7, 8, 7, 9],
    trendLabel: 'improving 12%',
    activities: ['Exercise', 'Reading'],
    journalSnippets: ['2026-12-08 [good] A good day — felt calm'],
  });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.aiMessage, 'You are trending up, nice work!');
  assert.deepEqual(body.tasks, [
    { title: 'Take a walk', description: 'Ten minutes outside.', points: 20 },
    { title: 'Journal', description: 'Write three lines.', points: 10 },
  ]);
  assert.match(groqCalls[0].messages[1].content, /Last 7 days mood index: 5, 6, -, 7, 8, 7, 9\. Trend: improving 12%\./);
});

test('insights without usable tasks is a 502 so the demo falls back', async () => {
  groqReply = 'not json at all';
  assert.equal((await call('/insights', { last7: [] })).status, 502);
});

test('analyze keeps reachable model links', async () => {
  groqReply = JSON.stringify({
    detectedMood: 'calm but tired',
    links: [
      { title: 'A', url: 'https://example.org/a' },
      { title: 'B', url: 'example.org/b' },
      { title: 'C', url: '<https://example.org/c>' },
    ],
  });
  const res = await call('/analyze', { scope: 'week', moodHistory: [{ dateKey: '2026-12-08', moodLevel: 4 }] });
  const body = await res.json();
  assert.equal(body.detectedMood, 'calm but tired');
  assert.deepEqual(body.links.map((l) => l.url), [
    'https://example.org/a',
    'https://example.org/b',
    'https://example.org/c',
  ]);
});

test('analyze swaps unreachable links for vetted ones', async () => {
  linkStatus = 404;
  groqReply = JSON.stringify({ detectedMood: 'stressed', links: [{ title: 'A', url: 'https://example.org/a' }] });
  const body = await (await call('/analyze', { scope: 'day', moodHistory: [] })).json();
  assert.equal(body.links.length, 5);
  assert.equal(body.links[0].title, 'Anxiety Disorders Overview');
});

test('resources keeps only catalog ids', async () => {
  groqReply = JSON.stringify({
    recommendations: [
      { id: 'sleep_foundation', reason: 'You logged short sleep.' },
      { id: 'made_up', reason: 'nope' },
    ],
  });
  const body = await (await call('/resources', { context: { avgMood: 5.5, activities: ['Sleep'] } })).json();
  assert.deepEqual(body.recommendations, [{ id: 'sleep_foundation', reason: 'You logged short sleep.' }]);
});

test('rate limits a busy client', async () => {
  groqReply = 'Hi.';
  let last;
  for (let i = 0; i < 41; i++) {
    last = await call('/chat', { message: 'hi' }, { sameIp: '192.0.2.1' });
  }
  assert.equal(last.status, 429);
});
