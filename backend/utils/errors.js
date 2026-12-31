// Our own errors carry a status and a message meant for people. Anything else
// may name internals, so it is logged and the person gets a plain sentence.
const sendError = (res, err) => {
  if (err.status) return res.status(err.status).json({ error: err.message });
  console.error('Request failed:', err);
  return res.status(500).json({ error: 'Something went wrong. Please try again.' });
};

module.exports = { sendError };
