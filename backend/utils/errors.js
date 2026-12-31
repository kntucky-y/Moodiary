// Database errors quote the value that failed, which can be journal or message
// text, so only the kind of error and where it happened are logged.
const describeError = (err) => ({
  name: err.name,
  code: err.code,
  status: err.status,
  fields: err.errors && Object.keys(err.errors),
  at: String(err.stack).split('\n').filter((line) => /^\s+at .*:\d+:\d+\)?$/.test(line)).slice(0, 5),
});

// Our own errors carry a status and a message meant for people. Anything else
// may name internals, so the person gets a plain sentence.
const sendError = (res, err) => {
  if (err.status) return res.status(err.status).json({ error: err.message });
  console.error('Request failed:', describeError(err));
  return res.status(500).json({ error: 'Something went wrong. Please try again.' });
};

module.exports = { describeError, sendError };
