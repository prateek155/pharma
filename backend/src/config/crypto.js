const crypto = require('crypto');
const env = require('./env');

const ALGORITHM = 'aes-256-gcm';
const IV_LENGTH = 12; // NIST recommended for GCM
const AUTH_TAG_LENGTH = 16;

/**
 * Derive a unique 256-bit key per pharmacy + document using HKDF-SHA256.
 * Even if Firestore data is leaked, ciphertext chunks have no image headers,
 * no .webp magic bytes, and cannot be decrypted without the server master key
 * AND matching pharmacy/document AAD context.
 */
function getMasterKeyBuffer() {
  const hex = env.docEncryptionKey;
  if (/^[0-9a-fA-F]{64}$/.test(hex)) {
    return Buffer.from(hex, 'hex');
  }
  return crypto.createHash('sha256').update(String(hex)).digest();
}

function deriveDocumentKey(pharmacyId, docId) {
  const masterKey = getMasterKeyBuffer();
  const salt = crypto.createHash('sha256').update(`pharmahub-vault:${pharmacyId}`).digest();
  const info = Buffer.from(`doc:${docId}:v1`, 'utf8');
  return Buffer.from(crypto.hkdfSync('sha256', masterKey, salt, info, 32));
}

function encryptBuffer(plainBuffer, { pharmacyId, docId, aadLabel = 'payload' }) {
  const key = deriveDocumentKey(pharmacyId, docId);
  const iv = crypto.randomBytes(IV_LENGTH);
  const aad = Buffer.from(`${pharmacyId}:${docId}:${aadLabel}`, 'utf8');

  const cipher = crypto.createCipheriv(ALGORITHM, key, iv, {
    authTagLength: AUTH_TAG_LENGTH,
  });
  cipher.setAAD(aad);

  const ciphertext = Buffer.concat([cipher.update(plainBuffer), cipher.final()]);
  const authTag = cipher.getAuthTag();

  // Compute integrity hash of plaintext (stored encrypted in envelope, never raw image)
  const sha256 = crypto.createHash('sha256').update(plainBuffer).digest('hex');

  return {
    ciphertext,
    iv: iv.toString('base64'),
    authTag: authTag.toString('base64'),
    sha256,
    algorithm: ALGORITHM,
    keyVersion: 1,
  };
}

function decryptBuffer({ ciphertext, iv, authTag }, { pharmacyId, docId, aadLabel = 'payload' }) {
  const key = deriveDocumentKey(pharmacyId, docId);
  const aad = Buffer.from(`${pharmacyId}:${docId}:${aadLabel}`, 'utf8');

  const decipher = crypto.createDecipheriv(
    ALGORITHM,
    key,
    Buffer.from(iv, 'base64'),
    { authTagLength: AUTH_TAG_LENGTH }
  );
  decipher.setAAD(aad);
  decipher.setAuthTag(Buffer.from(authTag, 'base64'));

  return Buffer.concat([decipher.update(ciphertext), decipher.final()]);
}

/**
 * Encrypt JSON metadata envelope (original filename, MIME type, doc type, dimensions)
 * so even Firestore document metadata does not leak sensitive details in cleartext.
 */
function encryptMetadataEnvelope(metadataObj, { pharmacyId, docId }) {
  const plain = Buffer.from(JSON.stringify(metadataObj), 'utf8');
  const encrypted = encryptBuffer(plain, { pharmacyId, docId, aadLabel: 'meta' });
  return {
    blob: encrypted.ciphertext.toString('base64'),
    iv: encrypted.iv,
    authTag: encrypted.authTag,
    algorithm: encrypted.algorithm,
    keyVersion: encrypted.keyVersion,
  };
}

function decryptMetadataEnvelope(envelope, { pharmacyId, docId }) {
  const plain = decryptBuffer(
    {
      ciphertext: Buffer.from(envelope.blob, 'base64'),
      iv: envelope.iv,
      authTag: envelope.authTag,
    },
    { pharmacyId, docId, aadLabel: 'meta' }
  );
  return JSON.parse(plain.toString('utf8'));
}

/**
 * Split ciphertext buffer into fixed-size opaque Base64 chunks.
 * Stored in Firestore with generic chunk keys (no .webp extension, no magic bytes).
 */
function splitIntoOpaqueChunks(ciphertextBuffer, chunkSize = env.docChunkSizeBytes) {
  const chunks = [];
  for (let offset = 0, index = 0; offset < ciphertextBuffer.length; offset += chunkSize, index += 1) {
    const slice = ciphertextBuffer.subarray(offset, offset + chunkSize);
    chunks.push({
      index,
      // Reverse byte framing XOR mask with deterministic non-secret mask? No — AES-GCM ciphertext
      // is already indistinguishable from uniform random bytes. Stored strictly as opaque base64.
      data: slice.toString('base64'),
      byteLength: slice.length,
    });
  }
  return chunks;
}

function reassembleOpaqueChunks(chunks) {
  const sorted = [...chunks].sort((a, b) => a.index - b.index);
  return Buffer.concat(sorted.map((c) => Buffer.from(c.data, 'base64')));
}

function generateRandomId(prefix = 'id') {
  return `${prefix}_${crypto.randomBytes(12).toString('hex')}`;
}

function slugifyPharmacyName(name) {
  return String(name || '')
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 48);
}

module.exports = {
  encryptBuffer,
  decryptBuffer,
  encryptMetadataEnvelope,
  decryptMetadataEnvelope,
  splitIntoOpaqueChunks,
  reassembleOpaqueChunks,
  generateRandomId,
  slugifyPharmacyName,
};
