const express = require('express');
const repo = require('../db/repository');
const { authenticate, requireRole } = require('../middleware/auth');

const router = express.Router();
router.use(authenticate);

// Super Admin: list all pharmacy chat threads with unread counts
router.get('/conversations', requireRole('super_admin'), async (_req, res, next) => {
  try {
    return res.json({ conversations: await repo.listChatConversations() });
  } catch (err) {
    return next(err);
  }
});

// Get messages for a pharmacy thread (owner only own, super admin any)
router.get('/messages/:pharmacyId', async (req, res, next) => {
  try {
    const pharmacyId = req.params.pharmacyId;
    if (req.user.role !== 'super_admin' && req.user.pharmacy_id !== pharmacyId) {
      return res.status(403).json({ error: 'Forbidden.' });
    }
    await repo.markChatRead(pharmacyId, req.user.role);
    const messages = await repo.listChatMessages(pharmacyId);
    return res.json({ messages });
  } catch (err) {
    return next(err);
  }
});

// REST fallback for sending chat message (Socket.IO handles real-time delivery)
router.post('/messages/:pharmacyId', async (req, res, next) => {
  try {
    const pharmacyId = req.params.pharmacyId;
    if (req.user.role !== 'super_admin' && req.user.pharmacy_id !== pharmacyId) {
      return res.status(403).json({ error: 'Forbidden.' });
    }
    const text = String(req.body?.message || '').trim();
    if (!text) return res.status(400).json({ error: 'Message cannot be empty.' });

    const saved = await repo.saveChatMessage({
      pharmacyId,
      senderId: req.user.id,
      senderRole: req.user.role,
      senderName: req.user.full_name,
      message: text.slice(0, 2000),
    });

    const io = req.app.get('io');
    if (io) {
      io.to(`pharmacy:${pharmacyId}`).emit('chat:message', saved);
      io.to('admin:lobby').emit('chat:conversation_updated', { pharmacyId, message: saved });
    }
    return res.status(201).json({ message: saved });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
