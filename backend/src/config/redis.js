const Redis = require('ioredis');
const env = require('./env');

let redisClient = null;
let redisDisabledReason = null;
const memoryCache = new Map();

const CACHE_TTL = Object.freeze({
  OWNER_PROFILE: 15 * 24 * 60 * 60, // 15 days (1,296,000s) — invalidated on profile/doc/subdomain/delete changes
  OWNER_MEDICINES: 15 * 60, // 15 minutes (900s) — invalidated on medicine/bill/daily-sales changes
  PUBLIC_PHARMACY: 24 * 60 * 60, // 24 hours (86,400s) — invalidated on profile/subdomain/delete changes
  PUBLIC_MEDICINES: 20 * 60, // 20 minutes (1,200s) — invalidated on medicine/bill/daily-sales/subdomain changes
  CLINIC_PROFILE: 15 * 24 * 60 * 60, // 15 days — invalidated on clinic profile/plan/subdomain changes
  PUBLIC_CLINIC_INFO: 24 * 60 * 60, // 24 hours — invalidated on clinic profile/timings/subdomain changes
  PUBLIC_CLINIC_SERVICES: 20 * 60, // 20 minutes — invalidated on clinic services add/edit/delete
});

function cleanRedisUrl(raw) {
  return String(raw || '')
    .trim()
    .replace(/^["']|["']$/g, '');
}

function getRedisClient() {
  if (redisDisabledReason) return null;
  const url = cleanRedisUrl(env.redisUrl);
  if (!url) return null;

  if (!/^rediss?:\/\//i.test(url)) {
    redisDisabledReason = 'REDIS_URL must start with redis:// or rediss://';
    console.warn(
      `[Redis] ${redisDisabledReason} (got "${url.slice(0, 12)}..."). Falling back to in-memory cache.`
    );
    return null;
  }

  if (!redisClient) {
    try {
      redisClient = new Redis(url, {
        maxRetriesPerRequest: 1,
        enableReadyCheck: true,
        lazyConnect: true,
        tls: url.toLowerCase().startsWith('rediss://')
          ? { rejectUnauthorized: false }
          : undefined,
        retryStrategy: (times) => (times > 3 ? null : Math.min(times * 500, 2000)),
      });
      redisClient.on('error', (err) => {
        console.warn('[Redis] Connection error, falling back to memory cache:', err.message);
      });
      redisClient.connect().catch((err) => {
        console.warn('[Redis] Initial connect failed:', err.message);
      });
    } catch (err) {
      redisDisabledReason = err.message;
      console.warn('[Redis] Failed to initialize client:', err.message);
      return null;
    }
  }
  return redisClient;
}

async function cacheGet(key) {
  const client = getRedisClient();
  if (client && client.status === 'ready') {
    try {
      const val = await client.get(key);
      return val ? JSON.parse(val) : null;
    } catch (err) {
      console.warn('[Redis] cacheGet failed, using memory fallback:', err.message);
    }
  }
  const entry = memoryCache.get(key);
  if (!entry) return null;
  if (entry.expiresAt < Date.now()) {
    memoryCache.delete(key);
    return null;
  }
  return entry.value;
}

async function cacheSet(key, value, ttlSeconds = 60) {
  const client = getRedisClient();
  if (client && client.status === 'ready') {
    try {
      await client.set(key, JSON.stringify(value), 'EX', ttlSeconds);
      return;
    } catch (err) {
      console.warn('[Redis] cacheSet failed, using memory fallback:', err.message);
    }
  }
  if (memoryCache.size > 500) {
    const oldestKey = memoryCache.keys().next().value;
    memoryCache.delete(oldestKey);
  }
  memoryCache.set(key, {
    value,
    expiresAt: Date.now() + ttlSeconds * 1000,
  });
}

async function cacheDel(patternOrKey) {
  const client = getRedisClient();
  if (client && client.status === 'ready') {
    try {
      if (patternOrKey.includes('*')) {
        const keys = await client.keys(patternOrKey);
        if (keys.length) await client.del(...keys);
      } else {
        await client.del(patternOrKey);
      }
      return;
    } catch (err) {
      console.warn('[Redis] cacheDel failed, using memory fallback:', err.message);
    }
  }
  if (patternOrKey.includes('*')) {
    const prefix = patternOrKey.replace('*', '');
    for (const key of memoryCache.keys()) {
      if (key.startsWith(prefix)) memoryCache.delete(key);
    }
  } else {
    memoryCache.delete(patternOrKey);
  }
}

module.exports = { CACHE_TTL, getRedisClient, cacheGet, cacheSet, cacheDel };
