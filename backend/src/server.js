const http = require('http');
const path = require('path');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
const { Server } = require('socket.io');

const env = require('./config/env');
const { initFirebase } = require('./config/firebase');
const { initDatabase } = require('./db/initDb');
const { resolveSubdomain } = require('./middleware/subdomain');
const { errorHandler, notFoundHandler } = require('./middleware/errorHandler');
const { attachSocketServer } = require('./services/socketService');
const { startNightlySalesSyncScheduler } = require('./services/dailySalesSyncService');
const repo = require('./db/repository');

const authRoutes = require('./routes/authRoutes');
const superAdminRoutes = require('./routes/superAdminRoutes');
const ownerRoutes = require('./routes/ownerRoutes');
const documentRoutes = require('./routes/documentRoutes');
const chatRoutes = require('./routes/chatRoutes');
const publicRoutes = require('./routes/publicRoutes');

const app = express();
const server = http.createServer(app);
const io = new Server(server, {
  cors: {
    origin: env.isProduction ? env.frontendOrigins : true,
    credentials: true,
  },
});

app.set('io', io);
app.set('trust proxy', 1);

app.use(
  helmet({
    contentSecurityPolicy: false, // Allows Tailwind CDN on static storefront preview
    crossOriginResourcePolicy: { policy: 'cross-origin' },
  })
);
app.use(
  cors({
    origin: env.isProduction ? env.frontendOrigins : true,
    credentials: true,
  })
);
app.use(express.json({ limit: '2mb' }));
app.use(express.urlencoded({ extended: true }));

const apiLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 240,
  standardHeaders: true,
  legacyHeaders: false,
});
app.use('/api', apiLimiter);

// Subdomain detection middleware
app.use(resolveSubdomain);

// API Routes
app.use('/api/public', publicRoutes);
app.use('/api/auth', authRoutes);
app.use('/api/super-admin', superAdminRoutes);
app.use('/api/owner', ownerRoutes);
app.use('/api/documents', documentRoutes);
app.use('/api/chat', chatRoutes);

// Public Legal Pages & Read-Only Storefront (Tailwind CSS + Skeleton Loading)
const publicDir = path.resolve(__dirname, '../public');
app.use('/static', express.static(publicDir));

app.get('/privacy-policy', (_req, res) => {
  res.sendFile(path.join(publicDir, 'privacy-policy.html'));
});

app.get('/terms-of-use', (_req, res) => {
  res.sendFile(path.join(publicDir, 'terms-of-use.html'));
});

// Direct path fallback for local preview: http://localhost:4000/p/gupta-pharmacy
app.get('/p/:slug', (_req, res) => {
  res.sendFile(path.join(publicDir, 'storefront.html'));
});

// Wildcard subdomain handler: https://gupta-pharmacy.pharmahub.in/
app.get('/', (req, res) => {
  if (req.pharmacySubdomainSlug) {
    return res.sendFile(path.join(publicDir, 'storefront.html'));
  }
  return res.json({
    name: 'PharmaHub SaaS Platform API',
    status: 'running',
    samplePublicStorefront: '/p/gupta-pharmacy',
    legal: {
      privacyPolicy: '/privacy-policy',
      termsOfUse: '/terms-of-use',
    },
    api: {
      health: '/api/public/health',
      storefront: '/api/public/storefront/:slug',
    },
  });
});

app.use('/api/*', notFoundHandler);
app.use(errorHandler);

// Real-time Socket.IO Chat
attachSocketServer(io);

async function bootstrap() {
  initFirebase();
  await initDatabase().catch((err) => {
    console.error('[Bootstrap] Database init error:', err.message);
  });

  // Auto-delete chat messages older than 7 days on startup and every 6 hours
  await repo.purgeOldChatMessages(7).catch(() => {});
  const cleanupTimer = setInterval(() => {
    repo.purgeOldChatMessages(7).catch((err) => {
      console.warn('[Chat Cleanup] Failed:', err.message);
    });
  }, 6 * 60 * 60 * 1000);
  cleanupTimer.unref();

  // Start nightly 10:00 PM IST daily sales -> medicine stock auto-sync scheduler
  startNightlySalesSyncScheduler(io);

  server.listen(env.port, () => {
    console.log(
      `\n[PharmaHub API] Running on http://localhost:${env.port}` +
        `\n[PharmaHub API] Public sample storefront: http://localhost:${env.port}/p/gupta-pharmacy` +
        `\n[PharmaHub API] Domain: *.${env.appDomain}\n`
    );
  });
}

if (require.main === module) {
  bootstrap();
}

module.exports = { app, server, io };
