const MAIL_SEND_TIMEOUT_MS = Number(process.env.MAIL_SEND_TIMEOUT_MS || 15000);
const MAILGUN_API_URL = 'https://api.mailgun.net/v3';

const readEnv = (key) => (process.env[key] || '').trim();

const escapeHtml = (value) =>
  String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');

// Mailgun reads commas in "to" as extra recipients, so allow one plain address only.
const SINGLE_ADDRESS = /^[^\s@,;:<>()"]+@[^\s@,;:<>()"]+$/;

// Returns '' for anything that is not one plain address, including the query
// objects a JSON body can smuggle in (for example { "$gt": "" }).
const normalizeEmail = (value) => {
  const email = typeof value === 'string' ? value.trim().toLowerCase() : '';
  return email.length <= 254 && SINGLE_ADDRESS.test(email) ? email : '';
};

const getMailgunConfig = () => {
  const apiKey = readEnv('MAILGUN_API_KEY');
  const domain = readEnv('MAILGUN_DOMAIN');
  if (!apiKey || !domain) {
    throw new Error(
      'Email is not configured. Set MAILGUN_API_KEY and MAILGUN_DOMAIN.'
    );
  }
  return {
    apiKey,
    domain,
    from: readEnv('MAIL_FROM') || `Moodiary <noreply@${domain}>`,
  };
};

const buildResetHtml = ({ name, code }) => `
  <p>Hi ${escapeHtml(name || 'there')},</p>
  <p>We received a request to reset the password for your Moodiary account.</p>
  <p>Use this verification code in the app to continue:</p>
  <p style="font-family:monospace;background:#f3f4f6;padding:12px;border-radius:6px;word-break:break-all;font-size:20px;letter-spacing:0.2em">${code}</p>
  <p>This code will expire in 10 minutes. If you did not request a reset, you can safely ignore this email.</p>
`;

async function sendEmail({ to, subject, html }) {
  if (typeof to !== 'string' || !SINGLE_ADDRESS.test(to)) {
    throw new Error('Invalid email recipient');
  }

  const { apiKey, domain, from } = getMailgunConfig();

  try {
    const response = await fetch(`${MAILGUN_API_URL}/${domain}/messages`, {
      method: 'POST',
      headers: {
        Authorization: `Basic ${Buffer.from(`api:${apiKey}`).toString('base64')}`,
      },
      body: new URLSearchParams({ from, to, subject, html }),
      signal: AbortSignal.timeout(MAIL_SEND_TIMEOUT_MS),
    });

    if (!response.ok) {
      const details = await response.text();
      const failure = new Error(`Mailgun API failed (${response.status}): ${details}`);
      failure.code = `MAILGUN_${response.status}`;
      throw failure;
    }
  } catch (error) {
    if (error && error.name === 'TimeoutError') {
      throw new Error('Email send timed out. Please try again.');
    }
    throw error;
  }

  return { delivered: true, provider: 'mailgun' };
}

async function sendPasswordResetEmail({ to, name, code }) {
  return sendEmail({
    to,
    subject: 'Reset your Moodiary password',
    html: buildResetHtml({ name, code }),
  });
}

// Goes to addresses nobody has confirmed yet, so it carries no text from the
// sign-up form that a stranger could use to send their own message.
async function sendVerificationEmail({ to, code }) {
  return sendEmail({
    to,
    subject: 'Confirm your email for Moodiary',
    html: `
      <p>Hi there,</p>
      <p>Enter this code in the app to finish creating your Moodiary account:</p>
      <p style="font-family:monospace;background:#f3f4f6;padding:12px;border-radius:6px;font-size:20px;letter-spacing:0.2em">${code}</p>
      <p>This code will expire in 10 minutes. If you did not sign up, you can safely ignore this email.</p>
    `,
  });
}

async function sendWeeklyReportEmail({ to, name, reportHtml }) {
  const html = `
    <p>Hi ${escapeHtml(name || 'there')},</p>
    <p>Here is your Moodiary weekly report.</p>
    ${reportHtml}
  `;

  return sendEmail({ to, subject: 'Your Moodiary weekly report', html });
}

module.exports = {
  escapeHtml,
  normalizeEmail,
  sendPasswordResetEmail,
  sendVerificationEmail,
  sendWeeklyReportEmail,
};
