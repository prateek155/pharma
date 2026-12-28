# PharmaHub — Multi-Tenant Pharmacy SaaS Platform

Complete pharmacy inventory, encrypted document vault, daily billing, weekly compliance tracking, real-time support chat, and public read-only subdomain catalog platform.

## Folder Structure

```text
pharma/
├── backend/                     # Node.js + Express + Socket.IO API + Neon PG + Firestore Vault + Redis
│   ├── config/
│   │   └── notification-control.json   # Editable notification control file (Super Admin)
│   ├── public/                  # Fast Tailwind CSS public pages (strictly read-only!)
│   │   ├── storefront.html      # <slug>.pharmahub.in & /p/<slug>
│   │   ├── privacy-policy.html
│   │   └── terms-of-use.html
│   ├── src/
│   │   ├── config/              # env, crypto (AES-256-GCM + HKDF), neon, firebase, redis
│   │   ├── db/                  # schema.sql, initDb.js, repository.js, mockStore.js
│   │   ├── middleware/          # auth, 24h password gate, profile gate, subdomain resolver
│   │   ├── routes/              # auth, superAdmin, owner, documents, chat, public
│   │   ├── services/            # documentVaultService, notificationControlService, socketService, weekUtils
│   │   └── server.js
│   └── tests/vault-and-api.test.js
├── super-admin/                 # Flutter (Dart) — WEB ONLY Super Admin Console
├── owner/                       # Flutter (Dart) — Responsive WEB + ANDROID + iOS Owner App
└── firebase/
    ├── firebase.json
    ├── firestore.rules          # Zero-trust deny-all client rules (Admin SDK only)
    └── firestore.indexes.json
```

> **Note on Dart & Tailwind CSS:** `super-admin/` and `owner/` are built in **Dart (Flutter)** with a unified Tailwind-inspired design token system (`TwColors`, card borders, spacing, badges, shimmer skeleton loaders). The fast public read-only subdomain storefront (`<slug>.pharmahub.in`) and public legal pages use real **Tailwind CSS** directly for instant loads and zero heavy bundle overhead.

## Security Architecture — Encrypted `.webp` Document Vault

Every uploaded pharmacy document (license, shop registration, shop photo) passes through `backend/src/services/documentVaultService.js`:
1. Validated as an image (`multer` memory buffer — never written raw to disk).
2. Auto-oriented, resized (max 1800×1800), EXIF/GPS-stripped, and converted to compressed **`.webp`** using `sharp`.
3. Encrypted with **AES-256-GCM** using a unique per-pharmacy + per-document key derived via **HKDF-SHA256** from `DOC_ENCRYPTION_KEY`.
4. Metadata (original filename, MIME type, dimensions, SHA-256 digest) is also encrypted inside an envelope.
5. Ciphertext is split into opaque fixed-size chunks (`chunks/c_0`, `chunks/c_1`, ...) with **no `.webp` extension and no `RIFF`/`WEBP` magic bytes** and stored in Cloud Firestore `encrypted_documents/{docId}`.
6. `firebase/firestore.rules` denies **all** direct client reads/writes (`allow read, write: if false;`). Only the backend Admin SDK reads/decrypts in memory via the authenticated endpoint `GET /api/documents/:docId/view`.

Even if the entire Firestore database is leaked, the stored document data is indistinguishable from random bytes and completely useless without the server's `DOC_ENCRYPTION_KEY`.

## Key Business Workflows

1. **Super Admin adds a new pharmacy** (`POST /api/super-admin/pharmacies`) with name, owner, contact, city, state, login ID, and temporary password.
2. **24-hour forced password change gate**: Owner login returns `mustChangePassword: true` and a 24h deadline. All owner data mutations return `403 PASSWORD_CHANGE_REQUIRED` until updated.
3. **Profile completion gate**: Owner must submit email, shop registration no., drug license no., uploaded encrypted `.webp` license document, and notification toggles (`app_notifications_enabled`, `whatsapp_notifications_enabled`). Until complete, medicine/billing creation returns `403 PROFILE_INCOMPLETE`.
4. **Public read-only subdomain release**: Once profile is complete, Super Admin clicks **Release Subdomain**. `https://<slug>.pharmahub.in` (locally `/p/<slug>`) goes live showing registration no., license no., contact details, medicine availability/quantity, and last update date. **All write methods (`POST`/`PUT`/`DELETE`) are strictly blocked (`403`).**
5. **Weekly Medicine Update Compliance**: Every medicine add/update/bill logs to `medicine_update_history` by ISO week. Super Admin's **Update History** matrix immediately flags pharmacies that missed any week in a month.
6. **Audit Logs**: Platform-wide for Super Admin; strictly `pharmacy_id`-scoped for Owners.

## Quick Start (Local Development)

### 1. Backend
```bash
cd backend
cp .env.example .env
npm install
npm test          # runs encryption + full end-to-end API tests
npm run dev       # runs on http://localhost:4000 (uses built-in dev mock store if DATABASE_URL is empty)
```
Sample public storefront immediately works at:
- `http://localhost:4000/p/gupta-pharmacy`
- `http://localhost:4000/privacy-policy`
- `http://localhost:4000/terms-of-use`

### 2. Demo Credentials (when `USE_MOCK_STORE=true`)
| Role | Login ID | Password | Notes |
| --- | --- | --- | --- |
| Super Admin | `admin@pharmahub.in` | `ChangeMe@123!` | Full platform console |
| Pharmacy Owner (Live) | `gupta-owner` | `Owner@123!` | Complete profile + live subdomain `gupta-pharmacy` |
| Pharmacy Owner (Pending) | `careplus-owner` | `Temp@123!` | Demonstrates 24h forced password change + profile gate |

### 3. Super Admin Web Portal (Dart / Flutter Web)
```bash
cd super-admin
flutter pub get
flutter run -d chrome
```

### 4. Pharmacy Owner App (Dart / Flutter Web + Android + iOS)
```bash
cd owner
flutter pub get
flutter run -d chrome   # or run on Android/iOS device/emulator
```
Pass `--dart-define=API_BASE_URL=http://<your-ip>:4000` when testing on a physical phone/emulator.

## Production Deployment Checklist
1. **Neon PostgreSQL**: Create database, set `DATABASE_URL` and `USE_MOCK_STORE=false`, run `npm run db:init`.
2. **Encryption Key**: Generate 32-byte hex key with `node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"` and set `DOC_ENCRYPTION_KEY`. Back it up securely in your secret manager.
3. **Firebase Auth & Firestore**: Set `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`. Deploy rules from `firebase/` using `firebase deploy --only firestore:rules`.
4. **Redis Caching**: Set `REDIS_URL` to enable distributed caching for public storefronts.
5. **Wildcard Subdomain DNS**: Add DNS record `*.pharmahub.in` pointing to your reverse proxy/load balancer forwarding `Host` / `X-Forwarded-Host` to the Express backend with TLS wildcard certificate.
