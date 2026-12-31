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
const PendingSignup = require('../models/PendingSignup');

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
    `${'a'.repeat(250)}@example.com`,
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

  // A new model fails this test until account deletion covers it. A pending
  // sign-up belongs to no account and expires by itself.
  const names = mongoose.modelNames().filter((name) => !['User', 'PendingSignup'].includes(name));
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

test('sign-up creates the account only after the emailed code', async (t) => {
  process.env.MAILGUN_API_KEY = 'test-only';
  process.env.MAILGUN_DOMAIN = 'mg.example.com';
  const realFetch = globalThis.fetch;
  let mailWorks = true;
  let sent;
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    if (!String(url).startsWith('https://api.mailgun.net/')) return realFetch(url, options);
    sent = options.body;
    return new Response('', { status: mailWorks ? 200 : 500 });
  });

  let row;
  t.mock.method(User, 'findOne', async () => null);
  const dropped = t.mock.method(PendingSignup, 'deleteOne', async () => ({}));
  t.mock.method(PendingSignup, 'deleteMany', async () => ({}));
  t.mock.method(PendingSignup, 'create', async (doc) => (row = new PendingSignup(doc)));
  t.mock.method(PendingSignup, 'findOneAndUpdate', async (filter) => {
    if (filter._id !== row._id || row.attempts >= filter.attempts.$lt) return null;
    row.attempts += 1;
    return row;
  });
  const created = t.mock.method(User, 'create', async (doc) => new User(doc));

  const form = { name: 'Buy <b>now</b>', email: 'Ana@Example.com', password: 'long-enough' };
  const signUp = () => send('POST', '/api/auth/register', form);
  const verify = (signupId, code) => send('POST', '/api/auth/verify-email', { signupId, code });

  const res = await signUp();
  assert.equal(res.status, 202);
  const body = await res.json();
  assert.deepEqual(Object.keys(body).sort(), ['email', 'signupId']);
  assert.equal(created.mock.callCount(), 0);
  assert.equal(sent.get('to'), 'ana@example.com');
  assert.ok(!sent.get('html').includes('Buy'));
  const code = sent.get('html').match(/\b\d{6}\b/)[0];
  assert.ok(!JSON.stringify(row).includes(code));

  const wrong = code === '111111' ? '222222' : '111111';
  assert.equal((await verify({ $ne: '' }, code)).status, 400);
  assert.equal((await verify(body.signupId, wrong)).status, 400);
  assert.equal(created.mock.callCount(), 0);

  const good = await verify(body.signupId, code);
  assert.equal(good.status, 201);
  assert.ok((await good.json()).token);
  assert.equal(created.mock.calls[0].arguments[0].email, 'ana@example.com');

  // The right code is refused once the guesses are used up.
  row.attempts = 5;
  assert.equal((await verify(body.signupId, code)).status, 400);

  mailWorks = false;
  t.mock.method(console, 'error', () => {});
  assert.equal((await signUp()).status, 502);
  assert.equal(dropped.mock.callCount(), 1);
});

test('one email address can only be sent so many codes', async () => {
  // Every call comes from a new address and stops at the password check.
  const statuses = await Promise.all(Array.from({ length: 21 }, async () =>
    (await send('POST', '/api/auth/register', {
      name: 'Ana', email: 'flood@example.com', password: 'short',
    })).status));
  assert.equal(statuses.filter((status) => status === 400).length, 20);
  assert.equal(statuses.filter((status) => status === 429).length, 1);
});

test('an account cannot move to an unconfirmed email', async (t) => {
  const user = { _id: userId, email: 'ana@example.com', save: async () => {} };
  t.mock.method(User, 'findById', async () => user);
  const res = await send('PATCH', `/api/users/${userId}`, {
    email: 'someone@example.com', currentPassword: 'long-enough',
  });
  assert.equal(res.status, 400);
  assert.equal(user.email, 'ana@example.com');
});

test('other people never receive an email address', async (t) => {
  const ana = {
    _id: new mongoose.Types.ObjectId(userId), name: 'Ana', email: 'ana@example.com',
  };
  const list = (docs) => {
    const query = { then: (done) => done(docs), lean: async () => docs };
    for (const step of ['select', 'sort', 'skip', 'limit']) query[step] = () => query;
    return query;
  };
  t.mock.method(User, 'findById', () =>
    Object.assign(Promise.resolve({ tokenVersion: 0 }), { lean: async () => ({}) }));
  t.mock.method(User, 'countDocuments', async () => 1);
  const find = t.mock.method(User, 'find', () => list([ana]));

  const res = await fetch(`${baseUrl}/api/users/search/query?query=@Example`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const text = await res.text();
  assert.equal(res.status, 200);
  assert.ok(text.includes('Ana') && !text.includes('ana@example.com'));
  // Part of an address must not match.
  assert.deepEqual(find.mock.calls[0].arguments[0].$or[1], { email: '@example' });
});

test('a friend request takes a user ID but no query object', async (t) => {
  const other = '507f1f77bcf86cd799439012';
  const asked = [];
  t.mock.method(User, 'findById', async (id) => {
    asked.push(String(id));
    return String(id) === userId ? { tokenVersion: 0 } : null;
  });
  assert.equal((await send('POST', '/api/friends/request', { userId: other })).status, 404);
  assert.ok(asked.includes(other));
  assert.equal(
    (await send('POST', '/api/friends/request', { userId: { $gt: '' } })).status, 400);
});

test('a block stops friend requests in both directions', async (t) => {
  const other = '507f1f77bcf86cd799439012';
  t.mock.method(User, 'findById', async (id) => ({ _id: id, tokenVersion: 0 }));
  t.mock.method(User, 'findOne', async () => ({ _id: other }));
  const blocked = t.mock.method(User, 'exists', async () => ({ _id: other }));

  for (const body of [{ userId: other }, { email: 'bob@example.com' }]) {
    assert.equal((await send('POST', '/api/friends/request', body)).status, 404);
  }
  assert.deepEqual(blocked.mock.calls[0].arguments[0].$or, [
    { _id: userId, blockedUsers: other },
    { _id: other, blockedUsers: userId },
  ]);
});
