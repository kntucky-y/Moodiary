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

// Mail apps ignore most stylesheets, so the light look is inline and only the
// dark colors sit in <style>.
const buildHtml = ({ title, preview, body }) => `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="color-scheme" content="light dark">
  <meta name="supported-color-schemes" content="light dark">
  <title>${title}</title>
  <style>
    @media (prefers-color-scheme: dark) {
      .page { background: #0c0f17 !important; }
      .card { background: #1b1f2c !important; border-color: #2e3446 !important; }
      .digit { background: #23283a !important; border-color: #a7a9b8 !important; }
      .text, .digit { color: #ffffff !important; }
      .muted { color: #a7a9b8 !important; }
    }
  </style>
</head>
<body class="page" style="margin:0;padding:0;background:#f7f5f2">
  <div style="display:none;max-height:0;overflow:hidden">${preview}</div>
  <table role="presentation" class="page" width="100%" cellpadding="0" cellspacing="0" style="background:#f7f5f2">
    <tr>
      <td align="center" style="padding:32px 12px;font-family:Lexend,'Trebuchet MS',Verdana,sans-serif">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px">
          <tr>
            <td class="text" style="padding:0 4px 16px;font-size:20px;font-weight:600;color:#1a1a2e">Moodiary</td>
          </tr>
          <tr>
            <td class="card text" style="padding:32px 24px;background:#ffffff;border:1px solid #e2ddd5;border-radius:20px;font-size:16px;line-height:1.6;color:#1a1a2e">
              <h1 class="text" style="margin:0 0 16px;font-size:24px;line-height:1.4;font-weight:600;color:#1a1a2e">${title}</h1>
              ${body}
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;

// No spaces between the boxes, so the code can be copied in one go.
const buildCodeHtml = ({ title, intro, code, ignore }) =>
  buildHtml({
    title,
    preview: `Your code is ${code}`,
    body: `<p style="margin:0 0 24px">${intro}</p>
              <p style="margin:0 0 24px;text-align:center;white-space:nowrap">${[...code]
                .map(
                  (digit) =>
                    `<span class="digit" style="display:inline-block;width:34px;margin:0 2px;border:1px solid #62626c;border-radius:12px;background:#ffffff;font-size:24px;line-height:48px;font-weight:600;text-align:center;color:#1a1a2e">${digit}</span>`
                )
                .join('')}</p>
              <p class="muted" style="margin:0;font-size:14px;color:#62626c">This code works for 10 minutes. ${ignore}</p>`,
  });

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
    html: buildCodeHtml({
      title: 'Reset your password',
      intro: `Hi ${escapeHtml(name || 'there')}, enter this code in the app to choose a new password.`,
      code,
      ignore: 'If you did not ask to reset your password, you can ignore this email.',
    }),
  });
}

// Goes to addresses nobody has confirmed yet, so it carries no text from the
// sign-up form that a stranger could use to send their own message.
async function sendVerificationEmail({ to, code }) {
  return sendEmail({
    to,
    subject: 'Confirm your email for Moodiary',
    html: buildCodeHtml({
      title: 'Confirm your email',
      intro: 'Enter this code in the app to finish creating your account.',
      code,
      ignore: 'If you did not sign up, you can ignore this email.',
    }),
  });
}

async function sendWeeklyReportEmail({ to, name, reportHtml }) {
  const html = buildHtml({
    title: 'Your weekly report',
    preview: 'Your last 7 days in Moodiary',
    body: `<p style="margin:0 0 16px">Hi ${escapeHtml(name || 'there')}, here is your week.</p>
    ${reportHtml}`,
  });

  return sendEmail({ to, subject: 'Your Moodiary weekly report', html });
}

module.exports = {
  escapeHtml,
  normalizeEmail,
  sendPasswordResetEmail,
  sendVerificationEmail,
  sendWeeklyReportEmail,
};
