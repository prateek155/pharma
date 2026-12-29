const env = require('../config/env');
const { cacheGet, cacheSet, cacheDel } = require('../config/redis');

function lockKey(loginId, ip) {
  const safeId = String(loginId || '').trim().toLowerCase();
  const safeIp = String(ip || 'unknown').trim().toLowerCase();
  return `auth:owner-lock:${safeIp}:${safeId}`;
}

async function checkOwnerLoginLock(loginId, ip) {
  const key = lockKey(loginId, ip);
  const record = await cacheGet(key);
  if (!record) return { locked: false, attempts: 0, retryAfterSeconds: 0 };

  if (record.lockedUntil && record.lockedUntil > Date.now()) {
    const retryAfterSeconds = Math.ceil((record.lockedUntil - Date.now()) / 1000);
    return {
      locked: true,
      attempts: Number(record.attempts || env.ownerLoginMaxAttempts),
      retryAfterSeconds,
    };
  }
  return {
    locked: false,
    attempts: Number(record.attempts || 0),
    retryAfterSeconds: 0,
  };
}

async function recordOwnerFailedLogin(loginId, ip) {
  const key = lockKey(loginId, ip);
  const maxAttempts = env.ownerLoginMaxAttempts;
  const lockSeconds = env.ownerLoginLockMinutes * 60;
  const current = (await cacheGet(key)) || { attempts: 0, lockedUntil: null };

  const attempts = Number(current.attempts || 0) + 1;
  if (attempts >= maxAttempts) {
    const lockedUntil = Date.now() + lockSeconds * 1000;
    await cacheSet(key, { attempts, lockedUntil }, lockSeconds);
    return {
      locked: true,
      attempts,
      remainingAttempts: 0,
      retryAfterSeconds: lockSeconds,
    };
  }

  await cacheSet(key, { attempts, lockedUntil: null }, lockSeconds);
  return {
    locked: false,
    attempts,
    remainingAttempts: maxAttempts - attempts,
    retryAfterSeconds: 0,
  };
}

async function clearOwnerFailedLogin(loginId, ip) {
  await cacheDel(lockKey(loginId, ip));
}

module.exports = {
  checkOwnerLoginLock,
  recordOwnerFailedLogin,
  clearOwnerFailedLogin,
};
