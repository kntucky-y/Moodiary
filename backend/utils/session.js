const jwt = require('jsonwebtoken');

const User = require('../models/User');

const signToken = (user) =>
  jwt.sign(
    { userId: user._id, tokenVersion: user.tokenVersion || 0 },
    process.env.JWT_SECRET,
    { expiresIn: '7d' },
  );

// Returns the user ID, or null when the token is invalid, the account is gone,
// or the password changed after the token was issued.
const resolveUserId = async (token) => {
  let decoded;
  try {
    decoded = jwt.verify(token, process.env.JWT_SECRET);
  } catch {
    return null;
  }

  const user = await User.findById(decoded.userId, 'tokenVersion');
  if (!user || (user.tokenVersion || 0) !== (decoded.tokenVersion || 0)) {
    return null;
  }
  return String(decoded.userId);
};

// Call before saving a new password. Push tokens go too, so signed-out devices
// stop receiving messages. A device that signs in again registers a new one.
const endSessions = (user) => {
  user.tokenVersion = (user.tokenVersion || 0) + 1;
  user.pushTokens = [];
};

module.exports = { endSessions, resolveUserId, signToken };
