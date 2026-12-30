const express = require('express');
const multer = require('multer');
const { cacheDel } = require('../config/redis');
const repo = require('../db/repository');
const { authenticate, requirePasswordUpdated } = require('../middleware/auth');
const {
  convertEncryptAndStoreDocument,
  fetchAndDecryptDocument,
} = require('../services/documentVaultService');

const router = express.Router();

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 8 * 1024 * 1024 }, // 8 MB max raw upload
  fileFilter: (_req, file, cb) => {
    if (!/^image\/(jpeg|jpg|png|webp|gif|tiff|bmp)$/i.test(file.mimetype)) {
      const err = new Error('Only image files (JPG, PNG, WEBP, GIF, TIFF) are allowed.');
      err.statusCode = 400;
      return cb(err);
    }
    return cb(null, true);
  },
});

const ALLOWED_CATEGORIES = new Set([
  'license',
  'shop_registration',
  'shop_photo',
  'pharmacist_photo',
  'gst_certificate',
  'other',
]);

/**
 * Upload an image document -> converted to .webp -> encrypted with AES-256-GCM + HKDF
 * -> split into opaque chunks -> stored in Firestore encrypted vault.
 */
router.post('/upload', authenticate, requirePasswordUpdated, upload.single('file'), async (req, res, next) => {
  try {
    if (!req.file) {
      return res.status(400).json({ error: 'Image file is required under field "file".' });
    }
    const category = ALLOWED_CATEGORIES.has(req.body?.category) ? req.body.category : 'license';
    const pharmacyId = req.user.role === 'super_admin' ? req.body?.pharmacyId : req.user.pharmacy_id;

    if (!pharmacyId) {
      return res.status(400).json({ error: 'Target pharmacyId is required.' });
    }

    const stored = await convertEncryptAndStoreDocument({
      fileBuffer: req.file.buffer,
      originalName: req.file.originalname,
      pharmacyId,
      docCategory: category,
      uploadedBy: req.user.id,
    });

    const record = await repo.saveDocumentRecord(stored);

    // Link pharmacist photo (compulsory) / license & shop photo (optional) to pharmacy profile
    if (category === 'pharmacist_photo') {
      const updated = await repo.updatePharmacyProfile(pharmacyId, { pharmacist_photo_doc_id: record.id });
      await cacheDel(`owner:profile:${pharmacyId}`);
      if (updated?.slug) await cacheDel(`public:pharmacy:${updated.slug}`);
    } else if (category === 'license') {
      const updated = await repo.updatePharmacyProfile(pharmacyId, { license_doc_id: record.id });
      await cacheDel(`owner:profile:${pharmacyId}`);
      if (updated?.slug) await cacheDel(`public:pharmacy:${updated.slug}`);
    } else if (category === 'shop_photo') {
      const updated = await repo.updatePharmacyProfile(pharmacyId, { shop_photo_doc_id: record.id });
      await cacheDel(`owner:profile:${pharmacyId}`);
      if (updated?.slug) await cacheDel(`public:pharmacy:${updated.slug}`);
    }

    await repo.logAudit({
      pharmacyId,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'DOCUMENT_UPLOADED_ENCRYPTED',
      entityType: 'document',
      entityId: record.id,
      description: `Uploaded & AES-256-GCM encrypted ${category} document (.webp) to ${record.storageBackend || record.storage_backend}`,
      metadata: {
        category,
        chunkCount: stored.chunkCount,
        plainSizeBytes: stored.plainSizeBytes,
        encryptedSizeBytes: stored.encryptedSizeBytes,
      },
      ipAddress: req.ip,
    });

    return res.status(201).json({
      document: record,
      message: 'Document converted to .webp, encrypted with AES-256-GCM, and stored securely.',
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * List metadata pointers (never leaks ciphertext or raw image).
 */
router.get('/pharmacy/:pharmacyId', authenticate, async (req, res, next) => {
  try {
    const targetId = req.params.pharmacyId;
    if (req.user.role !== 'super_admin' && req.user.pharmacy_id !== targetId) {
      return res.status(403).json({ error: 'Forbidden.' });
    }
    const documents = await repo.listPharmacyDocuments(targetId);
    return res.json({ documents });
  } catch (err) {
    return next(err);
  }
});

/**
 * Decrypts in-memory and streams .webp ONLY to authorized Super Admin or owning pharmacy.
 * Sets strict no-cache headers so decrypted bytes are never cached on disk/proxies.
 */
router.get('/:docId/view', authenticate, async (req, res, next) => {
  try {
    const record = await repo.getDocumentRecord(req.params.docId);
    if (!record) return res.status(404).json({ error: 'Document not found.' });

    const pharmacyId = record.pharmacy_id || record.pharmacyId;
    if (req.user.role !== 'super_admin' && req.user.pharmacy_id !== pharmacyId) {
      return res.status(403).json({ error: 'Forbidden.' });
    }

    const decrypted = await fetchAndDecryptDocument({ docId: record.id, pharmacyId });
    if (!decrypted) return res.status(404).json({ error: 'Encrypted vault payload not found.' });

    await repo.logAudit({
      pharmacyId,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'DOCUMENT_VIEWED',
      entityType: 'document',
      entityId: record.id,
      description: `Accessed decrypted ${record.doc_category || record.docCategory} document`,
      ipAddress: req.ip,
    });

    res.setHeader('Content-Type', 'image/webp');
    res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate, private');
    res.setHeader('Pragma', 'no-cache');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Content-Disposition', 'inline; filename="protected-document.webp"');
    return res.send(decrypted.buffer);
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
