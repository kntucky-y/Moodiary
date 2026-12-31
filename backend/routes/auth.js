const express = require('express');
const router = express.Router();
const bcrypt = require('bcryptjs');
const crypto = require('crypto');

const User = require('../models/User');
const PendingSignup = require('../models/PendingSignup');
const auth = require('../middleware/auth');
const { createRateLimiter } = require('../middleware/rate_limit');
const {
  normalizeEmail,
  sendPasswordResetEmail,
  sendVerificationEmail,
} = require('../utils/email');
const { verifyGoogleToken } = require('../utils/google');
const { endSessions, signToken } = require('../utils/session');
const { disconnectUser } = require('../socket');
const { describeError } = require('../utils/errors');

const CODE_LIFETIME_MS = 10 * 60 * 1000;
const MAX_CODE_ATTEMPTS = 5;

const loginLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 5,
  message: 'Too many login attempts. Please try again in 15 minutes.',
  keyGenerator: (req) => `login:${req.ip}`,
});

const googleLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 20,
  message: 'Too many login attempts. Please try again in 15 minutes.',
  keyGenerator: (req) => `google:${req.ip}`,
});

const registerLimiter = createRateLimiter({
  windowMs: 60 * 60 * 1000,
  // Asking for a new code counts too.
  max: 10,
  message: 'Too many sign-up attempts. Please try again later.',
  keyGenerator: (req) => `register:${req.ip}`,
});

// Limits emails to one address from many places. Kept above registerLimiter's
// max, so one client alone cannot block someone else's sign-up.
const registerEmailLimiter = createRateLimiter({
  windowMs: 60 * 60 * 1000,
  max: 20,
  message: 'Too many codes sent to this email. Please try again later.',
  keyGenerator: (req) =>
    `register-email:${normalizeEmail(req.body.email) || req.ip}`,
});

const verifyEmailLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 15,
  message: 'Too many attempts. Please try again later.',
  keyGenerator: (req) => `verify-email:${req.ip}`,
});

const passwordResetLimiter = createRateLimiter({
  windowMs: 60 * 60 * 1000,
  max: 3,
  message: 'Too many password reset requests. Please try again later.',
  keyGenerator: (req) => `password-reset:${req.ip}`,
});

const pushTokenLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 20,
  message: 'Too many push token updates. Please try again later.',
  keyGenerator: (req) => `push-token:${req.userId || req.ip}`,
});

const sanitizeUser = (user) => ({
  id: user._id,
  name: user.name,
  email: user.email,
  avatarUrl: user.avatarUrl,
  provider: user.provider,
  mbtiLatestType: user.mbtiLatestType || null,
  mbtiLastTestedAt: user.mbtiLastTestedAt || null,
  mbtiAttemptsCount: user.mbtiAttemptsCount || 0,
});

const respondWithAuth = (res, user, status = 200) => {
  const token = signToken(user);
  return res.status(status).json({ token, user: sanitizeUser(user) });
};

const hashToken = (token) =>
  crypto.createHash('sha256').update(token).digest('hex');

const generateCode = () =>
  crypto.randomInt(100000, 1000000).toString();

const ensurePasswordStrength = (password) =>
  typeof password === 'string' && password.trim().length >= 8;

const normalizePushToken = (token) =>
  typeof token === 'string' ? token.trim() : '';

// POST /api/auth/register
router.post('/register', registerLimiter, registerEmailLimiter, async (req, res) => {
  try {
    const { name, password } = req.body;

    if (!name || !req.body.email || !password) {
      return res.status(400).json({ error: 'All fields are required' });
    }

    const email = normalizeEmail(req.body.email);
    if (!email) {
      return res.status(400).json({ error: 'Enter a valid email address' });
    }

    if (typeof name !== 'string' || !name.trim()) {
      return res.status(400).json({ error: 'Enter a valid name' });
    }

    if (!ensurePasswordStrength(password)) {
      return res
        .status(400)
        .json({ error: 'Password must be at least 8 characters long' });
    }

    const existing = await User.findOne({ email });
    if (existing) {
      return res.status(409).json({ error: 'Email already in use' });
    }

    // Each sign-up gets its own ID and code, so nobody can change the password
    // of a sign-up someone else started for the same email.
    const code = generateCode();
    const pending = await PendingSignup.create({
      name,
      email,
      password: await bcrypt.hash(password, 12),
      codeHash: hashToken(code),
      expiresAt: new Date(Date.now() + CODE_LIFETIME_MS),
    });

    try {
      await sendVerificationEmail({ to: email, code });
    } catch (err) {
      console.error('Verification email send failed', describeError(err));
      await PendingSignup.deleteOne({ _id: pending._id });
      return res
        .status(502)
        .json({ error: 'We could not send the code. Please try again.' });
    }

    res.status(202).json({ signupId: pending._id, email });
  } catch (err) {
    console.error('Registration error', describeError(err));
    res.status(500).json({ error: 'Unable to register at this time' });
  }
});

// POST /api/auth/verify-email
router.post('/verify-email', verifyEmailLimiter, async (req, res) => {
  try {
    const { signupId, code } = req.body;
    if (typeof signupId !== 'string' || typeof code !== 'string' ||
        !/^\d{6}$/.test(code)) {
      return res.status(400).json({ error: 'Enter the 6-digit code' });
    }

    // Counting the attempt in the same step stops parallel guesses.
    const pending = await PendingSignup.findOneAndUpdate(
      {
        _id: signupId,
        attempts: { $lt: MAX_CODE_ATTEMPTS },
        expiresAt: { $gt: new Date() },
      },
      { $inc: { attempts: 1 } },
    );
    if (!pending) {
      return res
        .status(400)
        .json({ error: 'This code no longer works. Please ask for a new one.' });
    }
    if (pending.codeHash !== hashToken(code)) {
      return res.status(400).json({
        error: 'That code is not right. Check the newest email from us.',
      });
    }

    const user = await User.create({
      name: pending.name,
      email: pending.email,
      password: pending.password,
      provider: 'local',
    });
    await PendingSignup.deleteMany({ email: pending.email });

    respondWithAuth(res, user, 201);
  } catch (err) {
    if (err?.code === 11000) {
      return res.status(409).json({ error: 'Email already in use' });
    }
    console.error('Email verification error', describeError(err));
    res.status(500).json({ error: 'Unable to confirm your email at this time' });
  }
});

// POST /api/auth/login
router.post('/login', loginLimiter, async (req, res) => {
  try {
    const { password } = req.body;
    const email = normalizeEmail(req.body.email);

    if (!email || !password || typeof password !== 'string') {
      return res.status(400).json({ error: 'Email and password are required' });
    }

    const user = await User.findOne({ email });
    if (!user) {
      return res.status(401).json({ error: 'Invalid email or password' });
    }

    if (user.provider !== 'local') {
      return res.status(400).json({
        error: 'This account uses Google. Continue with Google, or use Forgot password to set a password.',
      });
    }

    const match = await bcrypt.compare(password, user.password);
    if (!match) {
      return res.status(401).json({ error: 'Invalid email or password' });
    }

    respondWithAuth(res, user);
  } catch (err) {
    console.error('Login error', describeError(err));
    res.status(500).json({ error: 'Unable to log in at this time' });
  }
});

// POST /api/auth/google
router.post('/google', googleLimiter, async (req, res) => {
  try {
    const google = await verifyGoogleToken(req.body.idToken);
    if (!google) {
      return res
        .status(401)
        .json({ error: 'Google sign-in did not work. Please try again.' });
    }

    const known = await User.findOne({ providerId: google.id });
    if (known) return respondWithAuth(res, known);

    const sameEmail = await User.findOne({ email: google.email });
    if (sameEmail) {
      if (!google.ownsEmail || sameEmail.providerId) {
        return res.status(409).json({
          error: 'This email already has an account. Log in with your password.',
        });
      }
      sameEmail.providerId = google.id;
      await sameEmail.save();
      return respondWithAuth(res, sameEmail);
    }

    const user = await User.create({
      name: google.name,
      email: google.email,
      avatarUrl: google.picture,
      provider: 'google',
      providerId: google.id,
    });
    respondWithAuth(res, user, 201);
  } catch (err) {
    if (err?.code === 11000) {
      return res.status(409).json({ error: 'Please try again.' });
    }
    console.error('Google sign-in error', describeError(err));
    res.status(500).json({ error: 'Unable to sign in with Google at this time' });
  }
});

// POST /api/auth/forgot-password
router.post('/forgot-password', passwordResetLimiter, async (req, res) => {
  try {
    const normalizedEmail = normalizeEmail(req.body.email);
    if (!normalizedEmail) {
      return res.status(400).json({ error: 'Email is required' });
    }

    const user = await User.findOne({ email: normalizedEmail });
    if (!user) {
      return res.json({
        message: 'If that email exists, a reset code has been sent',
      });
    }

    const resetCode = generateCode();
    user.resetToken = hashToken(resetCode);
    user.resetTokenExpires = new Date(Date.now() + CODE_LIFETIME_MS);
    await user.save();

    sendPasswordResetEmail({
      to: user.email,
      name: user.name,
      code: resetCode,
    }).catch((error) => {
      console.error('Password reset email send failed', describeError(error));
    });

    res.json({
      message: 'If that email exists, a reset code has been sent',
    });
  } catch (err) {
    console.error('Forgot password error', describeError(err));
    const message = String(err?.message || '');
    if (/timed out|timeout/i.test(message)) {
      return res.status(504).json({
        error: 'Email service timed out. Please try again in a moment.',
      });
    }

    res.status(500).json({ error: 'Unable to process request' });
  }
});

// POST /api/auth/reset-password
router.post('/reset-password', passwordResetLimiter, async (req, res) => {
  try {
    const { code, token, password } = req.body;
    const email = normalizeEmail(req.body.email);

    // Without the email, one guessed code would match any account mid-reset.
    if (!email) {
      return res.status(400).json({ error: 'Email is required' });
    }

    if (!password) {
      return res.status(400).json({ error: 'New password is required' });
    }

    if (!ensurePasswordStrength(password)) {
      return res
        .status(400)
        .json({ error: 'Password must be at least 8 characters long' });
    }

    const submittedCode = (code || token || '').toString().trim();
    if (!submittedCode) {
      return res.status(400).json({ error: 'Reset code is required' });
    }

    const user = await User.findOne({
      email,
      resetToken: hashToken(submittedCode),
      resetTokenExpires: { $gt: new Date() },
    });

    if (!user) {
      return res.status(400).json({ error: 'Reset code is invalid or expired' });
    }

    user.password = await bcrypt.hash(password, 12);
    user.resetToken = undefined;
    user.resetTokenExpires = undefined;
    user.provider = 'local';
    // A reset must also shut out a past owner of the address who used Google.
    // Gmail users are linked again the next time they continue with Google.
    user.providerId = undefined;
    endSessions(user);
    await user.save();
    disconnectUser(user._id);

    respondWithAuth(res, user);
  } catch (err) {
    console.error('Reset password error', describeError(err));
    res.status(500).json({ error: 'Unable to reset password' });
  }
});

// POST /api/auth/push-token
router.post('/push-token', auth, pushTokenLimiter, async (req, res) => {
  try {
    const token = normalizePushToken(req.body.token);
    if (!token) {
      return res.status(400).json({ error: 'Push token is required' });
    }

    await User.updateMany({}, { $pull: { pushTokens: token } });

    await User.findByIdAndUpdate(req.userId, {
      $addToSet: { pushTokens: token },
    });

    res.json({ status: 'registered' });
  } catch (err) {
    console.error('Push token registration error', describeError(err));
    res.status(500).json({ error: 'Unable to register push token' });
  }
});

// DELETE /api/auth/push-token
router.delete('/push-token', auth, pushTokenLimiter, async (req, res) => {
  try {
    const token = normalizePushToken(req.body.token);
    if (!token) {
      return res.status(400).json({ error: 'Push token is required' });
    }

    await User.findByIdAndUpdate(req.userId, {
      $pull: { pushTokens: token },
    });

    res.json({ status: 'removed' });
  } catch (err) {
    console.error('Push token removal error', describeError(err));
    res.status(500).json({ error: 'Unable to remove push token' });
  }
});

module.exports = router;
