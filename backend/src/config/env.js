const path = require('path');
const dotenv = require('dotenv');

dotenv.config({ path: path.resolve(__dirname, '../../.env') });

function parseBoolean(value, fallback = false) {
  if (value === undefined || value === null || value === '') return fallback;
  return String(value).toLowerCase() === 'true';
}

function parseList(value, fallback = []) {
  if (!value) return fallback;
  return value
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean);
}

const isProduction = process.env.NODE_ENV === 'production';

const env = {
  port: Number(process.env.PORT || 4000),
  nodeEnv: process.env.NODE_ENV || 'development',
  isProduction,
  appDomain: process.env.APP_DOMAIN || 'pharmahub.in',
  frontendOrigins: parseList(process.env.FRONTEND_ORIGINS, [
    'http://localhost:3000',
    'http://localhost:5000',
    'http://localhost:5001',
    'http://localhost:8080',
  ]).map((origin) => origin.replace(/\/+$/, '')),
  databaseUrl: process.env.DATABASE_URL || '',
  useMockStore:
    !isProduction && parseBoolean(process.env.USE_MOCK_STORE, false),
  ownerLoginMaxAttempts: Number(process.env.OWNER_LOGIN_MAX_ATTEMPTS || 5),
  ownerLoginLockMinutes: Number(process.env.OWNER_LOGIN_LOCK_MINUTES || 10),
  jwtSecret:
    process.env.JWT_SECRET ||
    'dev-only-pharmahub-jwt-secret-change-in-production-immediately',
  jwtExpiresIn: process.env.JWT_EXPIRES_IN || '12h',
  devAuthMode: !isProduction && parseBoolean(process.env.DEV_AUTH_MODE, false),
  smtp: {
    host: process.env.SMTP_HOST || '',
    port: Number(process.env.SMTP_PORT || 587),
    secure: parseBoolean(process.env.SMTP_SECURE, false),
    user: process.env.SMTP_USER || '',
    pass: process.env.SMTP_PASS || '',
    from: process.env.SMTP_FROM || process.env.SMTP_USER || 'no-reply@pharmahub.in',
  },
  docEncryptionKey:
    process.env.DOC_ENCRYPTION_KEY ||
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
  docChunkSizeBytes: Number(process.env.DOC_CHUNK_SIZE_BYTES || 262144),
  firebase: {
    projectId: process.env.FIREBASE_PROJECT_ID || '',
    clientEmail: process.env.FIREBASE_CLIENT_EMAIL || '',
    privateKey: (process.env.FIREBASE_PRIVATE_KEY || '').replace(/\\n/g, '\n'),
    credentialsPath: process.env.GOOGLE_APPLICATION_CREDENTIALS || '',
    databaseId: process.env.FIRESTORE_DATABASE_ID || '(default)',
  },
  redisUrl: process.env.REDIS_URL || '',
  seedSuperAdmin: {
    email: process.env.SEED_SUPER_ADMIN_EMAIL || 'admin@pharmahub.in',
    password: process.env.SEED_SUPER_ADMIN_PASSWORD || 'ChangeMe@123!',
    name: process.env.SEED_SUPER_ADMIN_NAME || 'Platform Owner',
  },
  notificationControlFile: path.resolve(
    __dirname,
    '../../',
    process.env.NOTIFICATION_CONTROL_FILE || './config/notification-control.json'
  ),
};

if (isProduction) {
  if (!process.env.DATABASE_URL) {
    throw new Error('DATABASE_URL (Neon PostgreSQL) is required in production.');
  }
  if (!process.env.DOC_ENCRYPTION_KEY || process.env.DOC_ENCRYPTION_KEY.length < 64) {
    throw new Error('DOC_ENCRYPTION_KEY (64 hex chars / 32 bytes) is required in production.');
  }
  if (!process.env.JWT_SECRET || process.env.JWT_SECRET.length < 32) {
    throw new Error('JWT_SECRET (>=32 chars) is required in production.');
  }
}

module.exports = env;
