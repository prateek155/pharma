const jwt = require('jsonwebtoken');
const env = require('../config/env');
const { getFirebaseServices } = require('../config/firebase');
const repo = require('../db/repository');

function attachSocketServer(io) {
  io.use(async (socket, next) => {
    try {
      const token =
        socket.handshake.auth?.token ||
        (socket.handshake.headers?.authorization || '').replace(/^Bearer\s+/i, '');
      if (!token) return next(new Error('Unauthorized'));

      let user = null;
      const { auth } = getFirebaseServices();
      if (auth) {
        try {
          const decoded = await auth.verifyIdToken(token);
          user = await repo.findUserByFirebaseUid(decoded.uid);
        } catch (_) {
          // fallback to JWT
        }
      }
      if (!user) {
        const payload = jwt.verify(token, env.jwtSecret);
        user = await repo.findUserById(payload.sub);
      }
      if (!user || !user.is_active) return next(new Error('Unauthorized'));
      socket.user = repo.sanitizeUser(user);
      return next();
    } catch (err) {
      return next(new Error('Unauthorized'));
    }
  });

  io.on('connection', (socket) => {
    const user = socket.user;

    if (user.role === 'super_admin') {
      socket.join('admin:lobby');
    } else if (user.pharmacy_id) {
      socket.join(`pharmacy:${user.pharmacy_id}`);
    }

    socket.on('chat:join', (pharmacyId) => {
      if (!pharmacyId) return;
      if (user.role === 'super_admin' || user.pharmacy_id === pharmacyId) {
        socket.join(`pharmacy:${pharmacyId}`);
      }
    });

    socket.on('chat:typing', ({ pharmacyId, isTyping }) => {
      if (!pharmacyId) return;
      if (user.role === 'super_admin' || user.pharmacy_id === pharmacyId) {
        socket.to(`pharmacy:${pharmacyId}`).emit('chat:typing', {
          pharmacyId,
          userName: user.full_name,
          role: user.role,
          isTyping: Boolean(isTyping),
        });
      }
    });

    socket.on('chat:send', async ({ pharmacyId, message }, ack) => {
      try {
        const targetPharmacyId = user.role === 'super_admin' ? pharmacyId : user.pharmacy_id;
        const cleanText = String(message || '').trim().slice(0, 2000);
        if (!targetPharmacyId || !cleanText) {
          if (typeof ack === 'function') ack({ ok: false, error: 'Invalid message.' });
          return;
        }
        const saved = await repo.saveChatMessage({
          pharmacyId: targetPharmacyId,
          senderId: user.id,
          senderRole: user.role,
          senderName: user.full_name,
          message: cleanText,
        });
        io.to(`pharmacy:${targetPharmacyId}`).emit('chat:message', saved);
        io.to('admin:lobby').emit('chat:conversation_updated', {
          pharmacyId: targetPharmacyId,
          message: saved,
        });
        if (typeof ack === 'function') ack({ ok: true, message: saved });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });
  });
}

module.exports = { attachSocketServer };
