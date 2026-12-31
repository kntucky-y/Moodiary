process.env.JWT_SECRET = 'test-only';
process.env.GROQ_API_KEY = 'test-only';
delete process.env.GROQ_MODEL;

const assert = require('node:assert/strict');
const { test } = require('node:test');
const express = require('express');
const Groq = require('groq-sdk');
const jwt = require('jsonwebtoken');

const { groqModelOptions } = require('../utils/groq');
const ChatHistory = require('../models/ChatHistory');
const User = require('../models/User');

test('only gpt-oss models get the reasoning settings', () => {
  assert.deepEqual(groqModelOptions(100, 'qwen/other'), {
    model: 'qwen/other', max_tokens: 100,
  });
  assert.ok(groqModelOptions(100).max_tokens > 100);
});

test('companion chat calls a model Groq still runs', async (t) => {
  t.mock.method(User, 'findById', async () => ({ tokenVersion: 0 }));
  t.mock.method(ChatHistory, 'findOne', async () => null);
  t.mock.method(ChatHistory, 'findOneAndUpdate', async () => ({}));
  const completions = Object.getPrototypeOf(new Groq({ apiKey: 'test-only' }).chat.completions);
  const create = t.mock.method(completions, 'create', async () => ({
    choices: [{ message: { content: 'Hi there' } }],
  }));

  const app = express();
  app.use(express.json());
  app.use('/api/chat', require('../routes/chat'));
  const server = app.listen(0, '127.0.0.1');
  t.after(() => server.close());
  await new Promise((resolve) => server.once('listening', resolve));

  const token = jwt.sign({ userId: '507f1f77bcf86cd799439011' }, 'test-only');
  const res = await fetch(`http://127.0.0.1:${server.address().port}/api/chat`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ companionName: 'Any', message: 'Hello' }),
  });
  assert.deepEqual([res.status, await res.json()], [200, { reply: 'Hi there' }]);
  const sent = create.mock.calls[0].arguments[0];
  assert.equal(sent.model, 'openai/gpt-oss-120b');
  assert.equal(sent.include_reasoning, false);
});
