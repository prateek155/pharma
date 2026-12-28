const Redis = require('ioredis');
const env = require('./env');

let redisClient = null;
const memoryCache = new Map();

function getRedisClient() {
  if (!env.redisUrl) return null;
  if (!redisClient) {
    redisClient = new Redis(env.redisUrl, {
      maxRetriesPerRequest: 2,
      enableReadyCheck: true,
      lazyConnect: true,
    });
    redisClient.on('error', (err) => {
      console.warn('[Redis] Connection error, falling back to memory cache:', err.message);
    });
    redisClient.connect().catch((err) => {
      console.warn('[Redis] Initial connect failed:', err.message);
    });
  }
  return redisClient;
}

async function cacheGet(key) {
  const client = getRedisClient();
  if (client && client.status === 'ready') {
    const val = await client.get(key);
    return val ? JSON.parse(val) : null;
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
    await client.set(key, JSON.stringify(value), 'EX', ttlSeconds);
    return;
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
    if (patternOrKey.includes('*')) {
      const keys = await client.keys(patternOrKey);
      if (keys.length) await client.del(...keys);
    } else {
      await client.del(patternOrKey);
    }
    return;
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
