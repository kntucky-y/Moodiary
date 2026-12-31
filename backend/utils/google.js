const { OAuth2Client } = require('google-auth-library');

const client = new OAuth2Client();

// Returns who signed in, or null when the token is not a current one that
// Google issued for this app.
const verifyGoogleToken = async (idToken) => {
  const audience = (process.env.GOOGLE_CLIENT_ID || '').trim();
  // Without an audience the library would accept tokens made for other apps.
  if (!audience || !idToken || typeof idToken !== 'string') return null;

  let payload;
  try {
    payload = (await client.verifyIdToken({ idToken, audience })).getPayload();
  } catch (err) {
    console.error('Google token rejected:', err.message.slice(0, 80));
    return null;
  }

  const email = (payload.email || '').toLowerCase();
  if (!payload.sub || !email || payload.email_verified !== true) return null;
  return {
    id: payload.sub,
    email,
    name: payload.name || 'Friend',
    picture: payload.picture,
    issuedAt: payload.iat * 1000,
    // For other addresses Google checked the email once, but it may have a new
    // owner since. See "Verify the Google ID token" in Google's docs.
    ownsEmail: email.endsWith('@gmail.com') || Boolean(payload.hd),
  };
};

module.exports = { verifyGoogleToken };
