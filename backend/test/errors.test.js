// Runs without a database or Groq: the calls a route reaches are mocked.
process.env.JWT_SECRET = 'test-only';
process.env.GROQ_API_KEY = 'test-only';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { after, before, mock, test } = require('node:test');
const express = require('express');
const jwt = require('jsonwebtoken');

const ChatHistory = require('../models/ChatHistory');
const JournalEntry = require('../models/JournalEntry');
const User = require('../models/User');

const userId = '507f1f77bcf86cd799439011';
let server;
let baseUrl;

before(async () => {
  mock.method(console, 'error', () => {});
  mock.method(User, 'findById', async () => ({ tokenVersion: 0 }));
  const app = express();
  app.use(express.json());
  app.use('/api/chat', require('../routes/chat'));
  app.use('/api/journal', require('../routes/journal'));
  app.use('/api/friends', require('../routes/friends'));
  server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());

const send = (method, path, body) => fetch(`${baseUrl}${path}`, {
  method,
  headers: {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${jwt.sign({ userId, tokenVersion: 0 }, process.env.JWT_SECRET)}`,
  },
  body: JSON.stringify(body),
});

test('people never see internal error text', async (t) => {
  const secret = 'E11000 internal detail\n  at home E11000 again';
  t.mock.method(JournalEntry, 'find', () => { throw new Error(secret); });
  const journal = await send('GET', '/api/journal');
  assert.equal(journal.status, 500);
  assert.doesNotMatch(await journal.text(), /E11000/);
  const logged = JSON.stringify(console.error.mock.calls.at(-1).arguments);
  assert.match(logged, /journal\.js/);
  assert.doesNotMatch(logged, /E11000/, 'values stay out of the log too');

  t.mock.method(ChatHistory, 'findOne', async () => null);
  const realFetch = globalThis.fetch;
  t.mock.method(globalThis, 'fetch', (url, options) => (
    String(url).startsWith(baseUrl)
      ? realFetch(url, options)
      : Promise.resolve(Response.json({ error: { message: secret } }, { status: 401 }))));
  const chat = await send('POST', '/api/chat', { companionName: 'Zen', message: 'Hi' });
  assert.equal(chat.status, 500);
  assert.match((await chat.json()).error, /cannot reply right now/);
});

test('messages written for people still reach them', async () => {
  const res = await send('GET', '/api/friends/not-an-id/messages');
  assert.equal(res.status, 400);
  assert.match((await res.json()).error, /friendship/i);
});

test('no route logs a whole error or its message', () => {
  const root = path.join(__dirname, '..');
  const files = fs.readdirSync(path.join(root, 'routes')).map((file) => `routes/${file}`);
  for (const file of [...files, 'middleware/auth.js', 'socket.js']) {
    const source = fs.readFileSync(path.join(root, file), 'utf8');
    assert.doesNotMatch(source, /console\.\w+\([^\n]*, (err|error)(\.message)?\)/, file);
  }
});
