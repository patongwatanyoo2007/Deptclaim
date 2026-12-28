function createRateLimiter({
  windowMs = 15 * 60 * 1000,
  max = 5,
  keyGenerator = (req) => req.ip || 'unknown',
  message = 'คำขอมากเกินไป กรุณาลองใหม่อีกครั้งในภายหลัง',
} = {}) {
  const hits = new Map();

  return function rateLimiter(req, res, next) {
    const now = Date.now();
    const key = String(keyGenerator(req) || 'unknown');
    const entry = hits.get(key);

    if (!entry || entry.resetAt <= now) {
      hits.set(key, { count: 1, resetAt: now + windowMs });
      return next();
    }

    if (entry.count >= max) {
      const retryAfterSeconds = Math.max(1, Math.ceil((entry.resetAt - now) / 1000));
      res.set('Retry-After', String(retryAfterSeconds));
      return res.status(429).json({ message });
    }

    entry.count += 1;
    return next();
  };
}

module.exports = { createRateLimiter };
