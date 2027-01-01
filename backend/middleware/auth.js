const { resolveUserId } = require('../utils/session');
const { describeError } = require('../utils/errors');

module.exports = async function authMiddleware(req, res, next) {
  const header = req.headers['authorization'];
  if (!header || !header.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'No token provided' });
  }

  let userId;
  try {
    userId = await resolveUserId(header.slice(7));
  } catch (err) {
    console.error('Session check error', describeError(err));
    return res.status(503).json({ error: 'Unable to check your login right now' });
  }

  if (!userId) {
    return res.status(401).json({ error: 'Invalid or expired token' });
  }
  req.userId = userId;
  next();
};
