const Redis = require('ioredis');
const env = require('./env');

let redisClient = null;
let redisDisabledReason = null;
const memoryCache = new Map();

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

module.exports = { getRedisClient, cacheGet, cacheSet, cacheDel };
