process.env.MAILGUN_API_KEY = 'test-only';
process.env.MAILGUN_DOMAIN = 'mg.example.com';

const assert = require('node:assert/strict');
const { test } = require('node:test');

const { sendPasswordResetEmail, sendVerificationEmail } = require('../utils/email');

test('code emails show one box per digit and never raw names', async (t) => {
  let html;
  t.mock.method(globalThis, 'fetch', async (url, { body }) => {
    html = body.get('html');
    return new Response('');
  });
  const boxes = () => html.match(/<p[^>]*>(<span class="digit"[^\n]*)<\/p>/)[1];

  await sendVerificationEmail({ to: 'ana@example.com', code: '402913' });
  assert.equal(boxes().match(/<span/g).length, 6);
  // Copied from the email, the code has no gaps.
  assert.equal(boxes().replace(/<[^>]+>/g, ''), '402913');

  await sendPasswordResetEmail({ to: 'ana@example.com', name: '<b>Ana</b>', code: '402913' });
  assert.match(html, /Hi &lt;b&gt;Ana&lt;\/b&gt;/);
  assert.equal(boxes().replace(/<[^>]+>/g, ''), '402913');
});
