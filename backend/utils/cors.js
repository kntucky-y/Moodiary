// Websites allowed to call the API from a browser. The mobile and desktop apps
// send no Origin header, so they work without being listed.
const allowedOrigins = (process.env.ALLOWED_ORIGINS || '')
  .split(',')
  .map((origin) => origin.trim())
  .filter(Boolean);

module.exports = { allowedOrigins };
