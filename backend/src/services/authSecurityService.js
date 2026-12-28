const crypto = require('crypto');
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

// ============================================================================
// SUPER ADMIN SERVER-SIDE MATH CAPTCHA (Single-use, 5-min TTL, answer hidden)
// ============================================================================
function captchaKey(challengeId) {
  return `auth:admin-captcha:${challengeId}`;
}

async function generateAdminCaptcha() {
  const opIndex = crypto.randomInt(0, 3); // 0 = +, 1 = -, 2 = *
  let a;
  let b;
  let question;
  let answer;

  if (opIndex === 0) {
    a = crypto.randomInt(5, 30);
    b = crypto.randomInt(2, 20);
    question = `${a} + ${b} = ?`;
    answer = a + b;
  } else if (opIndex === 1) {
    a = crypto.randomInt(15, 45);
    b = crypto.randomInt(3, 14);
    question = `${a} - ${b} = ?`;
    answer = a - b;
  } else {
    a = crypto.randomInt(2, 10);
    b = crypto.randomInt(2, 9);
    question = `${a} × ${b} = ?`;
    answer = a * b;
  }

  const challengeId = crypto.randomUUID();
  const answerHash = crypto
    .createHash('sha256')
    .update(`${challengeId}:${answer}:${env.jwtSecret}`)
    .digest('hex');

  const ttlSeconds = 300;
  await cacheSet(captchaKey(challengeId), { answerHash, createdAt: Date.now() }, ttlSeconds);

  return {
    challengeId,
    question,
    expiresInSeconds: ttlSeconds,
  };
}

async function verifyAdminCaptcha(challengeId, userAnswer) {
  const id = String(challengeId || '').trim();
  const rawAns = String(userAnswer ?? '').trim();
  if (!id || rawAns === '' || !/^-?\d+$/.test(rawAns)) {
    return { valid: false, reason: 'Please solve the security math question.' };
  }

  const key = captchaKey(id);
  const stored = await cacheGet(key);
  // Single-use: always consume immediately to block replay attacks
  await cacheDel(key);

  if (!stored || !stored.answerHash) {
    return { valid: false, reason: 'Security question expired. Please try the new question.' };
  }

  const parsedNum = Number.parseInt(rawAns, 10);
  const candidateHash = crypto
    .createHash('sha256')
    .update(`${id}:${parsedNum}:${env.jwtSecret}`)
    .digest('hex');

  const ok = crypto.timingSafeEqual(
    Buffer.from(stored.answerHash, 'hex'),
    Buffer.from(candidateHash, 'hex')
  );

  if (!ok) {
    return { valid: false, reason: 'Incorrect answer to the security math question.' };
  }
  return { valid: true };
}

module.exports = {
  checkOwnerLoginLock,
  recordOwnerFailedLogin,
  clearOwnerFailedLogin,
  generateAdminCaptcha,
  verifyAdminCaptcha,
};
