const sharp = require('sharp');
const { getFirebaseServices } = require('../config/firebase');
const {
  encryptBuffer,
  decryptBuffer,
  encryptMetadataEnvelope,
  decryptMetadataEnvelope,
  splitIntoOpaqueChunks,
  reassembleOpaqueChunks,
  generateRandomId,
} = require('../config/crypto');

/**
 * In-memory encrypted vault fallback ONLY when Firestore credentials are not configured yet.
 * Still stores strictly AES-256-GCM encrypted ciphertext chunks (zero raw images!).
 */
const devEncryptedVault = new Map();

const COLLECTION_NAME = 'encrypted_documents';
const CHUNKS_SUBCOLLECTION = 'chunks';

/**
 * Converts ANY uploaded image (JPEG, PNG, HEIC, WEBP, GIF, TIFF) into compressed .webp
 * (stripping EXIF/GPS metadata), then encrypts BOTH the binary payload AND the metadata
 * envelope using AES-256-GCM with an HKDF-SHA256 key derived uniquely per pharmacy+docId.
 *
 * Stored in Firestore as opaque base64 ciphertext chunks:
 *   - No `.webp` extension
 *   - No `RIFF....WEBP` magic bytes
 *   - Unreadable random noise even if Firestore is fully dumped or leaked
 */
async function convertEncryptAndStoreDocument({
  fileBuffer,
  originalName,
  pharmacyId,
  docCategory,
  uploadedBy,
}) {
  if (!fileBuffer || !Buffer.isBuffer(fileBuffer) || fileBuffer.length === 0) {
    throw new Error('Empty image buffer provided.');
  }

  // 1. Validate & convert image to stripped .webp
  let webpBuffer;
  let imgMeta;
  try {
    const pipeline = sharp(fileBuffer, { failOn: 'error' })
      .rotate() // auto-orient based on EXIF before stripping
      .resize({ width: 1800, height: 1800, fit: 'inside', withoutEnlargement: true })
      .webp({ quality: 82, effort: 4 });

    const { data, info } = await pipeline.toBuffer({ resolveWithObject: true });
    webpBuffer = data;
    imgMeta = info;
  } catch (err) {
    const error = new Error('Invalid or unsupported image file. Upload PNG, JPG, or WEBP.');
    error.statusCode = 400;
    throw error;
  }

  // 2. Generate opaque vault docId (contains NO pharmacy name, filename, or extension)
  const docId = generateRandomId('vdoc');

  // 3. Encrypt the .webp binary payload with AES-256-GCM + per-doc HKDF key
  const encryptedPayload = encryptBuffer(webpBuffer, {
    pharmacyId,
    docId,
    aadLabel: 'payload',
  });

  // 4. Encrypt metadata envelope so original name / mime / format stay hidden
  const encryptedMeta = encryptMetadataEnvelope(
    {
      originalName: String(originalName || 'document.webp').slice(0, 120),
      mimeType: 'image/webp',
      format: 'webp',
      width: imgMeta.width,
      height: imgMeta.height,
      docCategory,
      plainSha256: encryptedPayload.sha256,
      plainSizeBytes: webpBuffer.length,
      uploadedAt: new Date().toISOString(),
    },
    { pharmacyId, docId }
  );

  // 5. Split ciphertext into opaque fixed-size chunks
  const chunks = splitIntoOpaqueChunks(encryptedPayload.ciphertext);

  // 6. Persist strictly ciphertext to Firestore (or encrypted dev vault if Firebase not configured)
  const firestoreDoc = {
    v: 1,
    alg: encryptedPayload.algorithm,
    pRef: pharmacyId,
    iv: encryptedPayload.iv,
    tag: encryptedPayload.authTag,
    metaEnv: encryptedMeta,
    chunkCount: chunks.length,
    encBytes: encryptedPayload.ciphertext.length,
    createdAt: new Date().toISOString(),
  };

  const { firestore } = getFirebaseServices();
  let storageBackend = 'firestore_vault';

  if (firestore) {
    const docRef = firestore.collection(COLLECTION_NAME).doc(docId);
    const batch = firestore.batch();
    batch.set(docRef, firestoreDoc);
    for (const chunk of chunks) {
      const chunkRef = docRef.collection(CHUNKS_SUBCOLLECTION).doc(`c_${chunk.index}`);
      batch.set(chunkRef, { i: chunk.index, b: chunk.data, l: chunk.byteLength });
    }
    await batch.commit();
  } else {
    storageBackend = 'dev_encrypted_vault';
    devEncryptedVault.set(docId, {
      doc: firestoreDoc,
      chunks: chunks.map((c) => ({ i: c.index, b: c.data, l: c.byteLength })),
    });
  }

  return {
    id: docId,
    pharmacyId,
    docCategory,
    storageBackend,
    encryptedFormat: 'aes-256-gcm-webp',
    chunkCount: chunks.length,
    plainSizeBytes: webpBuffer.length,
    encryptedSizeBytes: encryptedPayload.ciphertext.length,
    uploadedBy,
  };
}

/**
 * Fetches opaque ciphertext chunks from Firestore, reassembles, verifies GCM auth tag,
 * and decrypts back into .webp bytes purely in memory (never written raw to disk).
 */
async function fetchAndDecryptDocument({ docId, pharmacyId }) {
  const { firestore } = getFirebaseServices();
  let firestoreDoc = null;
  let storedChunks = [];

  if (firestore) {
    const docRef = firestore.collection(COLLECTION_NAME).doc(docId);
    const snap = await docRef.get();
    if (!snap.exists) {
      return null;
    }
    firestoreDoc = snap.data();
    const chunkSnap = await docRef.collection(CHUNKS_SUBCOLLECTION).orderBy('i', 'asc').get();
    storedChunks = chunkSnap.docs.map((d) => d.data());
  } else {
    const entry = devEncryptedVault.get(docId);
    if (!entry) return null;
    firestoreDoc = entry.doc;
    storedChunks = entry.chunks;
  }

  if (firestoreDoc.pRef !== pharmacyId) {
    const err = new Error('Forbidden document scope mismatch.');
    err.statusCode = 403;
    throw err;
  }

  const ciphertext = reassembleOpaqueChunks(
    storedChunks.map((c) => ({ index: c.i, data: c.b }))
  );

  const webpBuffer = decryptBuffer(
    {
      ciphertext,
      iv: firestoreDoc.iv,
      authTag: firestoreDoc.tag,
    },
    { pharmacyId, docId, aadLabel: 'payload' }
  );

  const metadata = decryptMetadataEnvelope(firestoreDoc.metaEnv, {
    pharmacyId,
    docId,
  });

  return {
    buffer: webpBuffer,
    mimeType: metadata.mimeType || 'image/webp',
    metadata,
  };
}

/**
 * Inspect raw stored vault envelope (for security verification/tests only — returns ZERO plaintext).
 */
function inspectRawVaultEntry(docId) {
  return devEncryptedVault.get(docId) || null;
}

module.exports = {
  convertEncryptAndStoreDocument,
  fetchAndDecryptDocument,
  inspectRawVaultEntry,
};
