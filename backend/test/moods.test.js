// Runs without a database: the calls the route reaches are mocked.
process.env.JWT_SECRET = 'test-only';

const assert = require('node:assert/strict');
const { after, before, mock, test } = require('node:test');
const express = require('express');
const jwt = require('jsonwebtoken');

const MoodLog = require('../models/Mood');
const User = require('../models/User');

const userId = '507f1f77bcf86cd799439011';
let server;
let saved = null;

before(async () => {
  mock.method(User, 'findById', async () => ({ tokenVersion: 0 }));
  mock.method(MoodLog, 'findOne', async () => saved);
  mock.method(MoodLog, 'findOneAndUpdate', async (_, update) => {
    // Through the model, so its defaults count too.
    saved = new MoodLog({ userId, dateKey: '2026-01-16', ...update }).toObject();
    return saved;
  });
  const app = express();
  app.use(express.json());
  app.use('/api/moods', require('../routes/moods'));
  server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
});
after(() => server.close());

const post = async (body) => {
  const res = await fetch(`http://127.0.0.1:${server.address().port}/api/moods`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${jwt.sign({ userId, tokenVersion: 0 }, process.env.JWT_SECRET)}`,
    },
    body: JSON.stringify({ dateKey: '2026-01-16', ...body }),
  });
  return res.json();
};

test('a day with only finished tasks has no mood', async () => {
  const day = await post({ taskScore: 10 });
  assert.equal(day.moodLevel, null);
  assert.equal(day.moodLevelScore, 0);
  assert.equal(day.score, 10);

  const withMood = await post({ moodLevel: 4 });
  assert.equal(withMood.moodLevel, 4);
  assert.equal(withMood.score, 45);
});

test('a task needs a name, fair points and a state', async () => {
  const good = { title: 'Walk', points: 10, done: true };
  for (const bad of [
    { title: '' },
    { title: { $ne: null } },
    { title: 'x'.repeat(201) },
    { points: 21 },
    { points: -5 },
    { points: '10' },
    { done: 'yes' },
  ]) {
    assert.deepEqual(await post({ task: { ...good, ...bad } }), { error: 'Invalid task' });
  }
  assert.deepEqual(await post({ task: null }), { error: 'Invalid task' });
});

test('a row saved without a mood stays without one', () => {
  assert.equal(new MoodLog({ userId, dateKey: '2026-01-17' }).moodLevel ?? null, null);
});
