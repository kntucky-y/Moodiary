const { randomUUID } = require('crypto');
const mongoose = require('mongoose');

// A sign-up waiting for its email code. It becomes a User once the code is
// entered, and MongoDB deletes it when it expires.
const pendingSignupSchema = new mongoose.Schema({
  _id: { type: String, default: randomUUID },
  email: { type: String, required: true, index: true },
  name: { type: String, required: true, trim: true },
  password: { type: String, required: true },
  codeHash: { type: String, required: true },
  attempts: { type: Number, default: 0 },
  expiresAt: { type: Date, required: true },
});

pendingSignupSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });

module.exports = mongoose.model('PendingSignup', pendingSignupSchema);
