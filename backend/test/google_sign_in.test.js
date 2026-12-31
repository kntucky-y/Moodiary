// Runs without a database or Google: tokens are signed with a key made here.
process.env.JWT_SECRET = 'test-only';
process.env.GOOGLE_CLIENT_ID = 'moodiary-web';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { after, before, beforeEach, mock, test } = require('node:test');
const bcrypt = require('bcryptjs');
const express = require('express');
const { OAuth2Client } = require('google-auth-library');
const jwt = require('jsonwebtoken');

const User = require('../models/User');
const Friendship = require('../models/Friendship');

const userId = '507f1f77bcf86cd799439011';
const newKey = () => crypto.generateKeyPairSync('rsa', {
  modulusLength: 2048,
  publicKeyEncoding: { type: 'spki', format: 'pem' },
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
});
const google = newKey();
const stranger = newKey();
let server;
let baseUrl;
let visitor = 0;

const idToken = (claims = {}, key = google) => {
  const now = Math.floor(Date.now() / 1000);
  return jwt.sign({
    iss: 'https://accounts.google.com', aud: 'moodiary-web', sub: 'g-1',
    email: 'Ana@gmail.com', email_verified: true, name: 'Ana', picture: 'https://x.test/a.png',
    iat: now, exp: now + 3600, ...claims,
  }, key.privateKey, { algorithm: 'RS256', keyid: 'k1' });
};

const send = (method, path, body) => fetch(`${baseUrl}${path}`, {
  method,
  headers: {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${jwt.sign({ userId, tokenVersion: 0 }, process.env.JWT_SECRET)}`,
    'X-Forwarded-For': `10.0.1.${(visitor += 1)}`,
  },
  body: JSON.stringify(body),
});
const signIn = (token) => send('POST', '/api/auth/google', { idToken: token });

before(async () => {
  mock.method(console, 'error', () => {});
  mock.method(OAuth2Client.prototype, 'getFederatedSignonCertsAsync', async () => ({
    certs: { k1: google.publicKey }, format: 'PEM',
  }));
  const app = express();
  app.set('trust proxy', 1);
  app.use(express.json());
  app.use('/api/auth', require('../routes/auth'));
  app.use('/api/users', require('../routes/users'));
  server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});
beforeEach(() => { process.env.GOOGLE_CLIENT_ID = 'moodiary-web'; });
after(() => server.close());

test('only current Google tokens made for Moodiary are accepted', async (t) => {
  const findOne = t.mock.method(User, 'findOne', async () => null);
  const now = Math.floor(Date.now() / 1000);
  for (const [why, token] of [
    ['signed by someone else', idToken({}, stranger)],
    ['made for another app', idToken({ aud: 'other-app' })],
    ['wrong issuer', idToken({ iss: 'https://evil.example' })],
    ['expired', idToken({ iat: now - 7200, exp: now - 3600 })],
    ['unconfirmed email', idToken({ email_verified: false })],
    ['no email', idToken({ email: undefined })],
    ['unsigned', jwt.sign({ sub: 'g-1' }, '', { algorithm: 'none' })],
    ['query object', { $gt: '' }],
    ['missing', undefined],
  ]) {
    assert.equal((await signIn(token)).status, 401, why);
  }

  delete process.env.GOOGLE_CLIENT_ID;
  assert.equal((await signIn(idToken())).status, 401, 'Google not set up');
  assert.equal(findOne.mock.callCount(), 0);
});

test('a new person gets an account, and a known one is recognised by Google ID', async (t) => {
  const user = { _id: userId, name: 'Ana', email: 'ana@gmail.com', provider: 'google' };
  const findOne = t.mock.method(User, 'findOne', async () => null);
  const create = t.mock.method(User, 'create', async () => user);
  assert.equal((await signIn(idToken())).status, 201);
  assert.deepEqual(create.mock.calls[0].arguments[0], {
    name: 'Ana', email: 'ana@gmail.com', avatarUrl: 'https://x.test/a.png',
    provider: 'google', providerId: 'g-1',
  });

  findOne.mock.mockImplementation(async (query) => (query.providerId === 'g-1' ? user : null));
  const known = await signIn(idToken({ email: 'renamed@gmail.com' }));
  assert.equal(known.status, 200);
  assert.ok((await known.json()).token);
  assert.equal(create.mock.callCount(), 1);
});

test('an existing account opens only when Google controls the address', async (t) => {
  let account;
  t.mock.method(User, 'findOne', async (query) => (query.email ? account : null));
  const existing = (extra) => ({
    _id: userId, provider: 'local', password: 'hash', save: t.mock.fn(async () => {}), ...extra,
  });

  account = existing();
  assert.equal((await signIn(idToken())).status, 200);
  assert.equal(account.providerId, 'g-1');
  assert.equal(account.provider, 'local', 'the password keeps working');
  assert.equal(account.save.mock.callCount(), 1);

  account = existing();
  assert.equal((await signIn(idToken({ email: 'ana@outlook.com' }))).status, 409);
  assert.equal((await signIn(idToken({ email: 'ana@x.test', hd: 'x.test' }))).status, 200);

  account = existing({ providerId: 'someone-else' });
  assert.equal((await signIn(idToken())).status, 409);
  assert.equal(account.save.mock.callCount(), 0);
});

test('Google users confirm deletion with a fresh sign-in to the same account', async (t) => {
  const user = { tokenVersion: 0, providerId: 'g-1' };
  t.mock.method(User, 'findById', async () => user);
  // Reaching the cleanup means the person was confirmed; stop there.
  const cleanup = t.mock.method(Friendship, 'find', () => { throw new Error('stop'); });
  const remove = async (body) => (await send('DELETE', `/api/users/${userId}`, body)).status;
  const now = Math.floor(Date.now() / 1000);

  assert.equal(await remove({}), 400);
  assert.equal(await remove({ password: 'anything' }), 400);
  assert.equal(await remove({ googleToken: idToken({ sub: 'g-2' }) }), 401);
  assert.equal(await remove({ googleToken: idToken({ iat: now - 600 }) }), 401);
  user.providerId = undefined;
  assert.equal(await remove({ googleToken: idToken({ sub: undefined }) }), 401);
  assert.equal(cleanup.mock.callCount(), 0);

  user.providerId = 'g-1';
  assert.equal(await remove({ googleToken: idToken() }), 500);
  assert.equal(cleanup.mock.callCount(), 1);

  user.password = await bcrypt.hash('long-enough', 4);
  assert.equal(await remove({ password: 'wrong' }), 401);
});

test('a Google user without a password is told how to set one', async (t) => {
  t.mock.method(User, 'findById', async () => ({ tokenVersion: 0, providerId: 'g-1' }));
  const res = await send('PATCH', `/api/users/${userId}`, {
    currentPassword: 'x', newPassword: 'long-enough',
  });
  assert.equal(res.status, 400);
  assert.match((await res.json()).error, /Forgot password/);
});

test('resetting the password removes the Google link', async (t) => {
  const user = {
    _id: userId, email: 'ana@outlook.com', provider: 'google', providerId: 'g-1',
    tokenVersion: 0, save: t.mock.fn(async () => {}),
  };
  t.mock.method(User, 'findOne', async () => user);
  const res = await send('POST', '/api/auth/reset-password', {
    email: user.email, code: '123456', password: 'long-enough',
  });
  assert.equal(res.status, 200);
  assert.equal(user.save.mock.callCount(), 1);
  assert.equal(user.providerId, undefined);
  assert.ok(user.password);
});
