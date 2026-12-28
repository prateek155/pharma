const { Pool } = require('pg');
const env = require('./env');

let pool = null;

function getPool() {
  if (!env.databaseUrl) {
    return null;
  }
  if (!pool) {
    pool = new Pool({
      connectionString: env.databaseUrl,
      ssl: env.databaseUrl.includes('localhost') ? false : { rejectUnauthorized: false },
      max: 15,
      idleTimeoutMillis: 30000,
      connectionTimeoutMillis: 10000,
    });
    pool.on('error', (err) => {
      console.error('[Neon PG] Unexpected pool error:', err.message);
    });
  }
  return pool;
}

async function query(text, params) {
  const activePool = getPool();
  if (!activePool) {
    throw new Error('DATABASE_URL is not configured for Neon PostgreSQL.');
  }
  return activePool.query(text, params);
}

async function withTransaction(fn) {
  const activePool = getPool();
  if (!activePool) {
    throw new Error('DATABASE_URL is not configured for Neon PostgreSQL.');
  }
  const client = await activePool.connect();
  try {
    await client.query('BEGIN');
    const result = await fn(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

module.exports = { getPool, query, withTransaction };
