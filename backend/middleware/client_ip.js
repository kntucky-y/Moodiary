// On Railway, req.ip is one of its internal proxies, so visitors would share
// rate limits. Its edge puts the visitor's address in X-Real-IP. Elsewhere
// anyone could fake that header, so it is ignored.
module.exports = (req, res, next) => {
  const visitor = process.env.RAILWAY_ENVIRONMENT_ID && req.get('x-real-ip');
  if (visitor) Object.defineProperty(req, 'ip', { value: visitor });
  next();
};
