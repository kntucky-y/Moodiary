const assert = require('node:assert/strict');
const { test } = require('node:test');
const express = require('express');

const clientIp = require('../middleware/client_ip');
const { createRateLimiter } = require('../middleware/rate_limit');

test('login limits follow the visitor on Railway and ignore the header elsewhere', async (t) => {
  t.after(() => delete process.env.RAILWAY_ENVIRONMENT_ID);
  const app = express();
  app.set('trust proxy', 1);
  app.use(clientIp);
  app.use(createRateLimiter({ max: 1, keyGenerator: (req) => `login:${req.ip}` }));
  app.get('/', (req, res) => res.end());
  const server = app.listen(0, '127.0.0.1');
  t.after(() => server.close());
  await new Promise((resolve) => server.once('listening', resolve));

  const visit = async (visitor, proxy) =>
    (await fetch(`http://127.0.0.1:${server.address().port}/`, {
      headers: { 'X-Real-IP': visitor, 'X-Forwarded-For': proxy },
    })).status;

  process.env.RAILWAY_ENVIRONMENT_ID = 'test';
  assert.equal(await visit('203.0.113.1', '100.64.0.1'), 200);
  assert.equal(await visit('203.0.113.1', '100.64.0.2'), 429, 'another proxy, same visitor');
  assert.equal(await visit('203.0.113.2', '100.64.0.1'), 200, 'same proxy, another visitor');

  delete process.env.RAILWAY_ENVIRONMENT_ID;
  assert.equal(await visit('203.0.113.8', '198.51.100.1'), 200);
  assert.equal(await visit('203.0.113.9', '198.51.100.1'), 429, 'a faked header changes nothing');
});
