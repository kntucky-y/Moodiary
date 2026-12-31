// Runs without a database: every model call a route reaches is mocked.
process.env.JWT_SECRET = 'test-only';
process.env.ALLOWED_ORIGINS = 'https://app.example.com, http://localhost:8080';

const assert = require('node:assert/strict');
const { after, before, mock, test } = require('node:test');
const bcrypt = require('bcryptjs');
const cors = require('cors');
const express = require('express');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');

const { allowedOrigins } = require('../utils/cors');
const { normalizeEmail } = require('../utils/email');
const User = require('../models/User');
const Friendship = require('../models/Friendship');
const MoodLog = require('../models/Mood');

const userId = '507f1f77bcf86cd799439011';
const token = jwt.sign({ userId }, process.env.JWT_SECRET);
let server;
let baseUrl;
let visitor = 0;

before(async () => {
  // The login check looks the user up on every request.
  mock.method(User, 'findById', async () => ({ tokenVersion: 0 }));

  const app = express();
  app.set('trust proxy', 1);
  app.use(cors({ origin: allowedOrigins }));
  app.use(express.json());
  app.use('/api/auth', require('../routes/auth'));
  app.use('/api/users', require('../routes/users'));
  app.use('/api/friends', require('../routes/friends'));
  app.use('/api/moods', require('../routes/moods'));
  server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(() => {
  server.close();
  mock.restoreAll();
});

// Each call comes from a new address so the rate limiters stay out of the way.
const send = (method, path, body, auth = token) =>
  fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${auth}`,
      'X-Forwarded-For': `10.0.0.${(visitor += 1)}`,
    },
    body: JSON.stringify(body),
  });

test('normalizeEmail keeps one plain address and nothing else', () => {
  assert.equal(normalizeEmail('  Ana@Example.com '), 'ana@example.com');
  for (const bad of [
    { $gt: '' }, ['a@example.com'], null, undefined, 5, '', 'ana',
    'a@example.com,b@example.com', 'Ana <a@example.com>',
  ]) {
    assert.equal(normalizeEmail(bad), '');
  }
});

test('query objects in place of an email never reach the database', async (t) => {
  const findOne = t.mock.method(User, 'findOne', async () => null);
  const email = { $gt: '' };
  const password = 'long-enough';

  for (const [path, body] of [
    ['/api/auth/login', { email, password }],
    ['/api/auth/register', { name: 'Ana', email, password }],
    ['/api/auth/forgot-password', { email }],
    ['/api/auth/reset-password', { email, code: '123456', password }],
    ['/api/friends/request', { email }],
  ]) {
    assert.equal((await send('POST', path, body)).status, 400, path);
  }
  assert.equal(findOne.mock.callCount(), 0);
});

test('login still works with a normal email in any letter case', async (t) => {
  const password = await bcrypt.hash('long-enough', 4);
  const findOne = t.mock.method(User, 'findOne', async () => ({
    _id: userId, name: 'Ana', email: 'ana@example.com', provider: 'local', password,
  }));

  const good = await send('POST', '/api/auth/login', {
    email: 'Ana@Example.com', password: 'long-enough',
  });
  assert.equal(good.status, 200);
  assert.ok((await good.json()).token);
  assert.deepEqual(findOne.mock.calls[0].arguments[0], { email: 'ana@example.com' });

  const bad = await send('POST', '/api/auth/login', {
    email: 'ana@example.com', password: 'wrong-password',
  });
  assert.equal(bad.status, 401);
});

test('a reset code needs the email it was sent to', async (t) => {
  const findOne = t.mock.method(User, 'findOne', async () => null);
  const body = { code: '123456', password: 'long-enough' };

  assert.equal((await send('POST', '/api/auth/reset-password', body)).status, 400);
  assert.equal(findOne.mock.callCount(), 0);

  await send('POST', '/api/auth/reset-password', { ...body, email: 'ana@example.com' });
  assert.equal(findOne.mock.calls[0].arguments[0].email, 'ana@example.com');
});

test('mood dates must be YYYY-MM-DD text', async (t) => {
  const findOne = t.mock.method(MoodLog, 'findOne', async () => null);
  for (const dateKey of [{ $gt: '' }, '<b>today</b>', '2026/12/31']) {
    assert.equal((await send('POST', '/api/moods', { dateKey })).status, 400);
  }
  assert.equal(findOne.mock.callCount(), 0);
});

test('deleting an account clears every collection that holds user data', async (t) => {
  const password = await bcrypt.hash('long-enough', 4);
  t.mock.method(User, 'findById', async () => ({ password }));
  t.mock.method(Friendship, 'find', () => ({ distinct: async () => ['f1'] }));
  t.mock.method(User, 'updateMany', async () => ({}));
  const removed = t.mock.method(User, 'findByIdAndDelete', async () => ({}));
  const cleanup = t.mock.method(mongoose.model('ForumPost'), 'updateMany', async () => ({}));

  // A new model fails this test until account deletion covers it.
  const names = mongoose.modelNames().filter((name) => name !== 'User');
  const deletes = names.map((name) => [
    name,
    t.mock.method(mongoose.model(name), 'deleteMany', async () => ({})),
  ]);

  const wrong = await send('DELETE', `/api/users/${userId}`, { password: 'nope' });
  assert.equal(wrong.status, 401);
  assert.equal(removed.mock.callCount(), 0);

  const res = await send('DELETE', `/api/users/${userId}`, { password: 'long-enough' });
  assert.equal(res.status, 200);
  for (const [name, mock] of deletes) {
    assert.equal(mock.mock.callCount(), 1, `${name} was not cleared`);
  }
  assert.equal(removed.mock.callCount(), 1);

  const reports = deletes.find(([name]) => name === 'UserReport')[1];
  assert.deepEqual(reports.mock.calls[0].arguments[0], { reporterId: userId });

  // Mongoose must accept the comment and like cleanup as written.
  const [filter, update] = cleanup.mock.calls[0].arguments;
  cleanup.mock.restore();
  const query = mongoose.model('ForumPost').updateMany(filter, update);
  const cast = query._castUpdate(update);
  assert.equal(String(cast.$pull.comments.userId), userId);
  assert.ok(cast.$pull.comments.userId instanceof mongoose.Types.ObjectId);
  assert.ok(cast.$pull.reports.reporterId instanceof mongoose.Types.ObjectId);
});

test('only listed websites get browser access', async () => {
  const originFor = async (Origin) =>
    (await fetch(`${baseUrl}/api/moods`, { headers: { Origin } }))
      .headers.get('access-control-allow-origin');

  assert.equal(await originFor('https://app.example.com'), 'https://app.example.com');
  assert.equal(await originFor('http://localhost:8080'), 'http://localhost:8080');
  assert.equal(await originFor('https://evil.example'), null);
});

test('changing the password signs out every other device', async (t) => {
  const saved = {
    _id: userId,
    name: 'Ana',
    email: 'ana@example.com',
    password: await bcrypt.hash('long-enough', 4),
    tokenVersion: 0,
    pushTokens: ['old-phone'],
    save: async () => {},
  };
  t.mock.method(User, 'findById', async () => saved);
  const path = `/api/users/${userId}`;

  const renamed = await (await send('PATCH', path, { name: 'Ana B' })).json();
  assert.equal(renamed.token, undefined);
  assert.equal(saved.tokenVersion, 0);

  const changed = await send('PATCH', path, {
    currentPassword: 'long-enough', newPassword: 'even-longer',
  });
  assert.equal(changed.status, 200);
  const { token: newToken } = await changed.json();
  assert.deepEqual(saved.pushTokens, []);

  assert.equal((await send('PATCH', path, { name: 'Old' })).status, 401);
  assert.equal((await send('PATCH', path, { name: 'New' }, newToken)).status, 200);
});

test('resetting the password signs out every device', async (t) => {
  const saved = {
    _id: userId, email: 'ana@example.com', tokenVersion: 0, save: async () => {},
  };
  t.mock.method(User, 'findOne', async () => saved);
  t.mock.method(User, 'findById', async () => saved);

  const res = await send('POST', '/api/auth/reset-password', {
    email: 'ana@example.com', code: '123456', password: 'even-longer',
  });
  assert.equal(res.status, 200);
  assert.equal((await send('PATCH', `/api/users/${userId}`, { name: 'Old' })).status, 401);
});

test('logins stop working when the account is gone', async (t) => {
  t.mock.method(User, 'findById', async () => null);
  assert.equal((await send('POST', '/api/moods', {})).status, 401);
});
