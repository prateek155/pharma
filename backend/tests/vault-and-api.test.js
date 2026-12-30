const { test, describe, before, after } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const sharp = require('sharp');

process.env.USE_MOCK_STORE = 'true';
process.env.NODE_ENV = 'test';
process.env.PORT = '0';

const { app, server } = require('../src/server');
const {
  convertEncryptAndStoreDocument,
  fetchAndDecryptDocument,
  inspectRawVaultEntry,
} = require('../src/services/documentVaultService');

let baseUrl = '';

async function req(method, path, { token, body } = {}) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch (_) {}
  return { status: res.status, json, text, headers: res.headers };
}

before(async () => {
  await new Promise((resolve) => {
    server.listen(0, () => {
      const addr = server.address();
      baseUrl = `http://127.0.0.1:${addr.port}`;
      resolve();
    });
  });
});

after(async () => {
  await new Promise((resolve) => server.close(resolve));
});

describe('AES-256-GCM Encrypted .webp Document Vault', () => {
  test('converts image to .webp, encrypts payload+metadata, hides magic bytes, rejects wrong pharmacyId', async () => {
    // Create a valid tiny PNG buffer in memory
    const samplePng = await sharp({
      create: { width: 120, height: 80, channels: 4, background: { r: 16, g: 185, b: 129, alpha: 1 } },
    })
      .png()
      .toBuffer();

    const stored = await convertEncryptAndStoreDocument({
      fileBuffer: samplePng,
      originalName: 'secret-drug-license.png',
      pharmacyId: 'pharma-alpha',
      docCategory: 'license',
      uploadedBy: 'user-1',
    });

    assert.equal(stored.encryptedFormat, 'aes-256-gcm-webp');
    assert.ok(stored.id.startsWith('vdoc_'));

    // Raw vault contents MUST NOT contain WEBP/RIFF/PNG headers or filename
    const rawEntry = inspectRawVaultEntry(stored.id);
    assert.ok(rawEntry);
    const rawJson = JSON.stringify(rawEntry);
    assert.equal(rawJson.includes('secret-drug-license'), false);
    assert.equal(rawJson.includes('image/webp'), false);

    const rawCipherBytes = Buffer.from(rawEntry.chunks.map((c) => c.b).join(''), 'base64');
    assert.equal(rawCipherBytes.subarray(0, 4).toString('ascii') === 'RIFF', false);
    assert.equal(rawCipherBytes.includes(Buffer.from('WEBP')), false);

    // Wrong pharmacyId must fail decryption
    await assert.rejects(
      () => fetchAndDecryptDocument({ docId: stored.id, pharmacyId: 'pharma-beta' }),
      /Forbidden|mismatch/i
    );

    // Authorized decryption must yield a valid WEBP buffer (RIFF....WEBP)
    const decrypted = await fetchAndDecryptDocument({ docId: stored.id, pharmacyId: 'pharma-alpha' });
    assert.equal(decrypted.mimeType, 'image/webp');
    assert.equal(decrypted.buffer.subarray(0, 4).toString('ascii'), 'RIFF');
    assert.equal(decrypted.buffer.subarray(8, 12).toString('ascii'), 'WEBP');
  });
});

describe('PharmaHub End-to-End SaaS Lifecycle', () => {
  let adminToken;
  let ownerToken;
  let createdPharmacy;
  let createdDocId;

  test('Super Admin login works without math captcha & starts with zero demo data', async () => {
    const health = await req('GET', '/api/public/health');
    assert.equal(health.status, 200);
    assert.equal(health.json.status, 'ok');

    // Removed endpoint must return 404
    const removedCap = await req('GET', '/api/auth/admin-captcha');
    assert.equal(removedCap.status, 404);

    // Direct login with email + password succeeds
    const login = await req('POST', '/api/auth/login', {
      body: {
        portal: 'super_admin',
        loginId: 'admin@pharmahub.in',
        password: 'ChangeMe@123!',
      },
    });
    assert.equal(login.status, 200);
    assert.equal(login.json.user.role, 'super_admin');
    adminToken = login.json.token;

    // Zero sample/demo pharmacies present on clean boot
    const emptyPh = await req('GET', '/api/super-admin/pharmacies', { token: adminToken });
    assert.equal(emptyPh.status, 200);
    assert.equal(emptyPh.json.pharmacies.length, 0);
  });

  test('Owner login rate limiting locks account for 10 min after 5 failed attempts', async () => {
    for (let i = 1; i <= 4; i++) {
      const attempt = await req('POST', '/api/auth/login', {
        body: { portal: 'owner', loginId: 'ratelimit-test-owner', password: 'WrongPassword!' },
      });
      assert.equal(attempt.status, 401);
    }
    const fifth = await req('POST', '/api/auth/login', {
      body: { portal: 'owner', loginId: 'ratelimit-test-owner', password: 'WrongPassword!' },
    });
    assert.equal(fifth.status, 429);
    assert.equal(fifth.json.code, 'LOGIN_LOCKED');
    assert.ok(fifth.json.retryAfterSeconds >= 590);

    const sixth = await req('POST', '/api/auth/login', {
      body: { portal: 'owner', loginId: 'ratelimit-test-owner', password: 'WrongPassword!' },
    });
    assert.equal(sixth.status, 429);
    assert.equal(sixth.json.code, 'LOGIN_LOCKED');
  });

  test('Super Admin creates pharmacy with 24h forced password change', async () => {
    const res = await req('POST', '/api/super-admin/pharmacies', {
      token: adminToken,
      body: {
        name: 'Shree Ram Medical Store',
        ownerName: 'Suresh Verma',
        contactNo: '+91 9829011223',
        city: 'Udaipur',
        state: 'Rajasthan',
        email: 'suresh@shreerammedical.in',
        password: 'TempPassword@1',
        planCode: 'pro_299',
        planExpiresAt: new Date(Date.now() + 90 * 86400000).toISOString(),
      },
    });
    assert.equal(res.status, 201);
    createdPharmacy = res.json.pharmacy;
    assert.equal(createdPharmacy.slug, 'shree-ram-medical-store');
    assert.equal(createdPharmacy.plan_code, 'pro_299');
    assert.ok(createdPharmacy.plan_expires_at);
    assert.equal(createdPharmacy.email, 'suresh@shreerammedical.in');
    assert.equal(res.json.owner.login_id, 'suresh@shreerammedical.in');
    assert.equal(res.json.owner.email, 'suresh@shreerammedical.in');
    assert.equal(createdPharmacy.subdomain_status, 'PENDING');
    assert.equal(res.json.owner.must_change_password, true);
    assert.ok(res.json.owner.password_change_deadline);
  });

  test('Owner is blocked from adding medicine until password changed AND profile completed', async () => {
    const login = await req('POST', '/api/auth/login', {
      body: { loginId: 'suresh@shreerammedical.in', password: 'TempPassword@1' },
    });
    assert.equal(login.status, 200);
    assert.equal(login.json.gates.mustChangePassword, true);
    ownerToken = login.json.token;

    const blockedMed = await req('POST', '/api/owner/medicines', {
      token: ownerToken,
      body: { name: 'Ibuprofen 400mg', quantity: 50, mrp: 25 },
    });
    assert.equal(blockedMed.status, 403);
    assert.equal(blockedMed.json.code, 'PASSWORD_CHANGE_REQUIRED');

    // Change password
    const changed = await req('POST', '/api/auth/change-password', {
      token: ownerToken,
      body: { newPassword: 'StrongOwner@2026!' },
    });
    assert.equal(changed.status, 200);
    assert.equal(changed.json.user.must_change_password, false);

    // Still blocked until profile completed
    const blockedProfile = await req('POST', '/api/owner/medicines', {
      token: ownerToken,
      body: { name: 'Ibuprofen 400mg', quantity: 50, mrp: 25 },
    });
    assert.equal(blockedProfile.status, 403);
    assert.equal(blockedProfile.json.code, 'PROFILE_INCOMPLETE');
  });

  test('Owner uploads encrypted license doc, completes profile, admin releases read-only subdomain', async () => {
    // Subdomain release MUST fail before profile completion
    const earlyRelease = await req('POST', `/api/super-admin/pharmacies/${createdPharmacy.id}/subdomain`, {
      token: adminToken,
      body: { action: 'RELEASE' },
    });
    assert.equal(earlyRelease.status, 400);

    // Upload mandatory pharmacist photo via multipart form-data (license photo is now optional!)
    const imgBuf = await sharp({
      create: { width: 80, height: 60, channels: 3, background: { r: 30, g: 64, b: 175 } },
    }).jpeg().toBuffer();

    const profMissingPhoto = await req('PUT', '/api/owner/profile', {
      token: ownerToken,
      body: {
        email: 'suresh@shreerammedical.in',
        address: '14 Lake Palace Road',
        pincode: '313001',
        shop_registration_no: 'RJ-UDR-9012',
        license_no: 'DL-21B-2026-8812',
      },
    });
    assert.equal(profMissingPhoto.status, 200);
    assert.equal(profMissingPhoto.json.pharmacy.profile_completed, false);

    const form = new FormData();
    form.append('category', 'pharmacist_photo');
    form.append('file', new Blob([imgBuf], { type: 'image/jpeg' }), 'pharmacist.jpg');
    const uploadRes = await fetch(`${baseUrl}/api/documents/upload`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${ownerToken}` },
      body: form,
    });
    const uploadJson = await uploadRes.json();
    assert.equal(uploadRes.status, 201);
    createdDocId = uploadJson.document.id;

    // Complete profile with mandatory pharmacist photo, WhatsApp number & storefront template
    const profRes = await req('PUT', '/api/owner/profile', {
      token: ownerToken,
      body: {
        email: 'suresh@shreerammedical.in',
        address: '14 Lake Palace Road',
        pincode: '313001',
        shop_registration_no: 'RJ-UDR-9012',
        license_no: 'DL-21B-2026-8812',
        pharmacist_photo_doc_id: createdDocId,
        whatsapp_number: '919829011223',
        whatsapp_message: 'Hi from Shree Ram Medical!',
        storefront_template: 'modern_dark',
        app_notifications_enabled: true,
        whatsapp_notifications_enabled: true,
      },
    });
    assert.equal(profRes.status, 200);
    assert.equal(profRes.json.pharmacy.profile_completed, true);
    assert.equal(profRes.json.pharmacy.whatsapp_number, '919829011223');
    assert.equal(profRes.json.pharmacy.storefront_template, 'modern_dark');

    // Owner can now add medicines & bills
    const medRes = await req('POST', '/api/owner/medicines', {
      token: ownerToken,
      body: { name: 'Ibuprofen 400mg', quantity: 50, mrp: 25, unit: 'Strip', category: 'Pain Relief' },
    });
    assert.equal(medRes.status, 201);

    // Admin releases subdomain
    const release = await req('POST', `/api/super-admin/pharmacies/${createdPharmacy.id}/subdomain`, {
      token: adminToken,
      body: { action: 'RELEASE' },
    });
    assert.equal(release.status, 200);
    assert.equal(release.json.pharmacy.subdomain_status, 'ACTIVE');

    // Public read-only catalog works & uses independent split Redis caches (24h pharmacy, 20m medicines)
    const { CACHE_TTL } = require('../src/config/redis');
    assert.equal(CACHE_TTL.OWNER_PROFILE, 15 * 24 * 60 * 60);
    assert.equal(CACHE_TTL.OWNER_MEDICINES, 15 * 60);
    assert.equal(CACHE_TTL.PUBLIC_PHARMACY, 24 * 60 * 60);
    assert.equal(CACHE_TTL.PUBLIC_MEDICINES, 20 * 60);

    const pubGet = await req('GET', `/api/public/storefront/${createdPharmacy.slug}`);
    assert.equal(pubGet.status, 200);
    assert.equal(pubGet.json.readOnly, true);
    assert.equal(pubGet.json.pharmacy.licenseNo, 'DL-21B-2026-8812');
    assert.equal(pubGet.json.pharmacy.whatsappNumber, '919829011223');
    assert.equal(pubGet.json.pharmacy.storefrontTemplate, 'modern_dark');
    assert.equal(pubGet.json.medicines.length, 1);
    assert.equal(pubGet.json.cache.pharmacyCached, false);
    assert.equal(pubGet.json.cache.medicinesCached, false);
    // Must not expose private email, internal DB id, or docs
    assert.equal(pubGet.json.pharmacy.email, undefined);
    assert.equal(pubGet.json.pharmacy.license_doc_id, undefined);
    assert.equal(pubGet.json.pharmacy.pharmacyId, undefined);

    // Second call hits BOTH public:pharmacy:<slug> and public:medicines:<slug>
    const pubGetCached = await req('GET', `/api/public/storefront/${createdPharmacy.slug}`);
    assert.equal(pubGetCached.status, 200);
    assert.equal(pubGetCached.json.cached, true);
    assert.equal(pubGetCached.json.cache.pharmacyCached, true);
    assert.equal(pubGetCached.json.cache.medicinesCached, true);

    // Owner profile cache (15d) warms on first GET, hits on second GET, and invalidates cleanly on PUT
    const ownerProf1 = await req('GET', '/api/owner/profile', { token: ownerToken });
    assert.equal(ownerProf1.status, 200);
    assert.equal(Boolean(ownerProf1.json.cached), false);
    const ownerProf2 = await req('GET', '/api/owner/profile', { token: ownerToken });
    assert.equal(ownerProf2.status, 200);
    assert.equal(ownerProf2.json.cached, true);

    const profUpdate = await req('PUT', '/api/owner/profile', {
      token: ownerToken,
      body: {
        email: 'suresh@shreerammedical.in',
        address: '15 Lake Palace Road',
        pincode: '313001',
        shop_registration_no: 'RJ-UDR-9012',
        license_no: 'DL-21B-2026-8812',
        license_doc_id: createdDocId,
        app_notifications_enabled: true,
        whatsapp_notifications_enabled: true,
      },
    });
    assert.equal(profUpdate.status, 200);

    // After profile update: public:pharmacy:<slug> refreshes, while public:medicines:<slug> stays cached!
    const pubAfterProfile = await req('GET', `/api/public/storefront/${createdPharmacy.slug}`);
    assert.equal(pubAfterProfile.status, 200);
    assert.equal(pubAfterProfile.json.pharmacy.address, '15 Lake Palace Road');
    assert.equal(pubAfterProfile.json.cache.pharmacyCached, false);
    assert.equal(pubAfterProfile.json.cache.medicinesCached, true);

    // Public write MUST be strictly blocked
    const pubPost = await req('POST', `/api/public/storefront/${createdPharmacy.slug}`, {
      body: { name: 'Hack' },
    });
    assert.equal(pubPost.status, 403);
  });

  test('Owner audit logs removed & monthly compliance check', async () => {
    const ownerLogs = await req('GET', '/api/owner/audit-logs', { token: ownerToken });
    assert.equal(ownerLogs.status, 404);

    const month = new Date().toISOString().slice(0, 7);
    const comp = await req('GET', `/api/super-admin/compliance?month=${month}`, { token: adminToken });
    assert.equal(comp.status, 200);
    assert.ok(Array.isArray(comp.json.weeks));
    assert.ok(Array.isArray(comp.json.pharmacies));
  });

  test('Dashboard totalMedicines, notification permissions, FCM send & pharmacy details', async () => {
    const dash = await req('GET', '/api/super-admin/dashboard', { token: adminToken });
    assert.equal(dash.status, 200);
    assert.ok(dash.json.totalMedicines >= 1);
    assert.ok(dash.json.totalUnitsInStock >= 1);

    const perms = await req('GET', '/api/super-admin/notification-permissions', { token: adminToken });
    assert.equal(perms.status, 200);
    assert.ok(perms.json.summary.totalPharmacies >= 1);
    const targetPerm = perms.json.pharmacies.find((p) => p.pharmacyId === createdPharmacy.id);
    assert.equal(targetPerm.appNotificationsEnabled, true);
    assert.equal(targetPerm.whatsappNotificationsEnabled, true);

    const sent = await req('POST', '/api/super-admin/notifications/send', {
      token: adminToken,
      body: {
        pharmacyId: createdPharmacy.id,
        title: 'Stock Reminder',
        message: 'Please refresh your weekly stock.',
      },
    });
    assert.equal(sent.status, 201);
    assert.equal(sent.json.notification.message, 'Please refresh your weekly stock.');

    const inbox = await req('GET', '/api/owner/notifications', { token: ownerToken });
    assert.equal(inbox.status, 200);
    assert.ok(inbox.json.notifications.some((n) => n.title === 'Stock Reminder'));
    assert.ok(inbox.json.unreadCount >= 1);

    const ownerDash = await req('GET', '/api/owner/dashboard', { token: ownerToken });
    assert.equal(ownerDash.status, 200);
    assert.ok(Array.isArray(ownerDash.json.medicineDistribution));
    assert.ok(Array.isArray(ownerDash.json.salesSeries));
    assert.equal(ownerDash.json.salesSeries.length, 7);
    assert.equal(ownerDash.json.stats.totalMedicines, 1);

    const details = await req('GET', `/api/super-admin/pharmacies/${createdPharmacy.id}/details`, {
      token: adminToken,
    });
    assert.equal(details.status, 200);
    assert.equal(details.json.pharmacy.id, createdPharmacy.id);
    assert.equal(details.json.medicineStats.totalMedicines, 1);
    assert.ok(Array.isArray(details.json.weeklyHistory));
    assert.ok(Array.isArray(details.json.recentAuditLogs));
  });

  test('Pharmacies/Audit/Compliance pagination & sorting + 7-day chat auto-delete', async () => {
    const pharmRes = await req(
      'GET',
      '/api/super-admin/pharmacies?page=1&limit=20&sortBy=state&sortDir=asc',
      { token: adminToken }
    );
    assert.equal(pharmRes.status, 200);
    assert.equal(pharmRes.json.pagination.limit, 20);
    assert.ok(Array.isArray(pharmRes.json.filters.states));
    assert.ok(Array.isArray(pharmRes.json.filters.cities));

    const auditAsc = await req(
      'GET',
      '/api/super-admin/audit-logs?page=1&limit=20&sort=asc',
      { token: adminToken }
    );
    assert.equal(auditAsc.status, 200);
    assert.equal(auditAsc.json.pagination.limit, 20);
    assert.ok(auditAsc.json.logs.length >= 2);
    assert.ok(
      new Date(auditAsc.json.logs[0].created_at).getTime() <=
        new Date(auditAsc.json.logs[1].created_at).getTime()
    );

    const month = new Date().toISOString().slice(0, 7);
    const compPage = await req(
      'GET',
      `/api/super-admin/compliance?month=${month}&page=1&limit=50`,
      { token: adminToken }
    );
    assert.equal(compPage.status, 200);
    assert.equal(compPage.json.pagination.limit, 50);

    // 7-day chat cleanup deletes old messages safely
    const repo = require('../src/db/repository');
    const oldSaved = await repo.saveChatMessage({
      pharmacyId: createdPharmacy.id,
      senderId: 'u-old',
      senderRole: 'owner',
      senderName: 'Old Owner',
      message: 'This message is 10 days old',
    });
    oldSaved.created_at = new Date(Date.now() - 10 * 86400000).toISOString();
    const removed = await repo.purgeOldChatMessages(7);
    assert.ok(removed >= 1);
  });

  test('Enhanced dashboard charts, expiry, complete CSV report & doctors endpoints', async () => {
    const dash = await req('GET', '/api/super-admin/dashboard?months=6', { token: adminToken });
    assert.equal(dash.status, 200);
    assert.ok(Array.isArray(dash.json.monthlyRevenueSeries));
    assert.equal(dash.json.monthlyRevenueSeries.length, 6);
    assert.ok(Array.isArray(dash.json.medicineDistribution));
    assert.ok(dash.json.todayInquiries !== undefined);
    assert.ok(dash.json.totalRevenue !== undefined);

    const expiry = await req('GET', '/api/super-admin/expiry?days=60', { token: adminToken });
    assert.equal(expiry.status, 200);
    assert.ok(Array.isArray(expiry.json.items));

    const reportJson = await req('GET', '/api/super-admin/reports/complete', { token: adminToken });
    assert.equal(reportJson.status, 200);
    assert.ok(Array.isArray(reportJson.json.pharmacies));
    assert.ok(Array.isArray(reportJson.json.stateBreakdown));

    const reportCsv = await req('GET', '/api/super-admin/reports/complete?format=csv', { token: adminToken });
    assert.equal(reportCsv.status, 200);
    assert.ok(reportCsv.text.includes('Pharmacy Name'));

    const addedDoc = await req('POST', '/api/super-admin/doctors', {
      token: adminToken,
      body: {
        doctorName: 'Dr. Priya Nair',
        city: 'Jaipur',
        phone: '+91 9829112233',
        specialization: 'Cardiologist',
      },
    });
    assert.equal(addedDoc.status, 201);
    assert.equal(addedDoc.json.doctor.specialization, 'Cardiologist');

    const docs = await req('GET', '/api/super-admin/doctors', { token: adminToken });
    assert.equal(docs.status, 200);
    assert.ok(docs.json.doctors.some((d) => d.doctorName === 'Dr. Priya Nair'));

    // Paginated Users summary + filters
    const usersPage = await req('GET', '/api/super-admin/users?page=1&limit=20', { token: adminToken });
    assert.equal(usersPage.status, 200);
    assert.ok(usersPage.json.summary.totalUsers >= 1);
    assert.equal(usersPage.json.pagination.limit, 20);

    // Audit Logs CSV + actions list
    const auditCsv = await req('GET', '/api/super-admin/audit-logs?format=csv', { token: adminToken });
    assert.equal(auditCsv.status, 200);
    assert.ok(auditCsv.text.includes('TIMESTAMP') || auditCsv.text.includes('Timestamp'));

    // Compliance summary + Bulk Reminder to missed pharmacies
    const month = new Date().toISOString().slice(0, 7);
    const comp = await req('GET', `/api/super-admin/compliance?month=${month}&page=1&limit=20`, { token: adminToken });
    assert.equal(comp.status, 200);
    assert.ok(comp.json.summary.complianceRate !== undefined);
    assert.ok(comp.json.pharmacies[0].medicineCount !== undefined);

    const bulk = await req('POST', '/api/super-admin/notifications/send-bulk-missed', {
      token: adminToken,
      body: { month },
    });
    assert.equal(bulk.status, 201);
    assert.ok(typeof bulk.json.count === 'number');
  });

  test('Owner bulk import, suppliers, staff attendance/salary & permanent account delete', async () => {
    const imported = await req('POST', '/api/owner/medicines/bulk-import', {
      token: ownerToken,
      body: {
        medicines: [
          { name: 'Cough Syrup X', manufacturer: 'Cipla', category: 'Syrup', quantity: 100, unit: 'ml', mrp: 95 },
          { name: 'Tab Dolo 500', manufacturer: 'Micro Labs', category: 'Tablet', quantity: 200, unit: 'Tablets', mrp: 30 },
        ],
      },
    });
    assert.equal(imported.status, 201);
    assert.equal(imported.json.importedCount, 2);

    const sup = await req('POST', '/api/owner/suppliers', {
      token: ownerToken,
      body: { supplier_name: 'Suresh', shop_name: 'Mahaveer Pharma', phone: '+91 9988776655' },
    });
    assert.equal(sup.status, 201);

    // Verify Redis/memory cache hit & invalidation on suppliers and medicines
    const supList1 = await req('GET', '/api/owner/suppliers', { token: ownerToken });
    assert.equal(supList1.status, 200);
    const supList2 = await req('GET', '/api/owner/suppliers', { token: ownerToken });
    assert.equal(supList2.json.cached, true);

    // Adding a medicine invalidates public:medicines:<slug> while public:pharmacy:<slug> stays cached!
    const pubAfterMed = await req('GET', `/api/public/storefront/${createdPharmacy.slug}`);
    assert.equal(pubAfterMed.status, 200);
    assert.equal(pubAfterMed.json.cache.pharmacyCached, true);
    assert.equal(pubAfterMed.json.cache.medicinesCached, false);
    assert.equal(pubAfterMed.json.medicines.length, 3);

    const meds1 = await req('GET', '/api/owner/medicines', { token: ownerToken });
    assert.equal(meds1.status, 200);
    const meds2 = await req('GET', '/api/owner/medicines', { token: ownerToken });
    assert.equal(meds2.json.cached, true);

    // Super Admin pharmacy details reuses shared 15d owner:profile & 15m owner:medicines caches
    const adminProfWarm = await req('GET', '/api/owner/profile', { token: ownerToken });
    assert.equal(adminProfWarm.status, 200);
    const sharedCacheDetails = await req('GET', `/api/super-admin/pharmacies/${createdPharmacy.id}/details`, {
      token: adminToken,
    });
    assert.equal(sharedCacheDetails.status, 200);
    assert.equal(sharedCacheDetails.json.cache.profileCached, true);
    assert.equal(sharedCacheDetails.json.cache.medicinesCached, true);

    const stf = await req('POST', '/api/owner/staff', {
      token: ownerToken,
      body: { name: 'Karan Singh', role_title: 'Helper', phone: '+91 9811220099', monthly_salary: 12000 },
    });
    assert.equal(stf.status, 201);
    const staffId = stf.json.staff.id;

    const att = await req('POST', '/api/owner/staff/attendance', {
      token: ownerToken,
      body: { staff_id: staffId, status: 'PRESENT' },
    });
    assert.equal(att.status, 200);
    assert.equal(att.json.attendance.status, 'PRESENT');

    const todayStr = new Date().toISOString().slice(0, 10);
    const monthStartStr = `${todayStr.slice(0, 7)}-01`;
    const attSummary = await req(
      'GET',
      `/api/owner/staff/attendance/summary?from=${monthStartStr}&to=${todayStr}`,
      { token: ownerToken }
    );
    assert.equal(attSummary.status, 200);
    assert.ok(Array.isArray(attSummary.json.summary));
    const targetStaffSummary = attSummary.json.summary.find((s) => s.staff_id === staffId);
    assert.ok(targetStaffSummary);
    assert.ok(targetStaffSummary.presentCount >= 1);
    assert.equal(targetStaffSummary.attendancePercent, 100);
    assert.ok(Array.isArray(targetStaffSummary.records));

    const inqRes = await req('POST', '/api/public/inquiries', {
      body: {
        pharmacy_name: 'Kisan Medical Hall',
        owner_name: 'Ramesh Patel',
        contact_no: '+91 9829001122',
        city: 'Kota',
        state: 'Rajasthan',
        plan_name: 'Growth',
        billing_cycle: '3 Months',
        plan_price: '₹549/3 mo',
        message: 'Want Growth quarterly plan.',
      },
    });
    assert.equal(inqRes.status, 201);
    assert.ok(inqRes.json.inquiryId);

    const adminInqs = await req('GET', '/api/super-admin/inquiries', { token: adminToken });
    assert.equal(adminInqs.status, 200);
    const savedInq = adminInqs.json.inquiries.find((i) => i.pharmacy_name === 'Kisan Medical Hall');
    assert.ok(savedInq);
    assert.equal(savedInq.plan_name, 'Growth');
    assert.equal(savedInq.billing_cycle, '3 Months');
    assert.equal(savedInq.plan_price, '₹549/3 mo');

    const sal = await req('POST', '/api/owner/staff/salaries', {
      token: ownerToken,
      body: {
        staff_id: staffId,
        salary_month: new Date().toISOString().slice(0, 7),
        amount: 12000,
        status: 'PAID',
        payment_mode: 'UPI',
      },
    });
    assert.equal(sal.status, 201);
    assert.equal(sal.json.salary.status, 'PAID');

    // Daily Sales Register + 10:00 PM IST Auto-Stock Sync
    const { msUntilNext10PmIst } = require('../src/services/dailySalesSyncService');
    const delayMs = msUntilNext10PmIst();
    assert.ok(delayMs > 0 && delayMs <= 24 * 60 * 60 * 1000);

    const stockMed = await req('POST', '/api/owner/medicines', {
      token: ownerToken,
      body: { name: 'Dolo 650 Register Test', category: 'Tablet', quantity: 500, unit: 'Strips', mrp: 20, selling_price: 20 },
    });
    assert.equal(stockMed.status, 201);
    const medId = stockMed.json.medicine.id;

    // Enter sold = 4 today (stays PENDING until 10 PM sync, total = 4 * 20 = 80)
    const sale1 = await req('POST', '/api/owner/daily-sales', {
      token: ownerToken,
      body: { medicine_id: medId, sold_qty: 4 },
    });
    assert.equal(sale1.status, 201);
    assert.equal(sale1.json.entry.sync_status, 'PENDING');
    assert.equal(sale1.json.entry.stock_before, 500);
    assert.equal(sale1.json.entry.stock_after_preview, 496);
    assert.equal(sale1.json.entry.unit_price_snapshot, 20);
    assert.equal(sale1.json.entry.total_price, 80);
    const entryId = sale1.json.entry.id;

    // Main stock stays 500 before sync; live available_qty is 496
    const medsCheck = await req('GET', '/api/owner/daily-sales/medicines', { token: ownerToken });
    const targetMed = medsCheck.json.medicines.find((m) => m.id === medId);
    assert.equal(targetMed.stock_qty, 500);
    assert.equal(targetMed.pending_sold_qty, 4);
    assert.equal(targetMed.available_qty, 496);

    // Oversell blocked
    const oversell = await req('POST', '/api/owner/daily-sales', {
      token: ownerToken,
      body: { medicine_id: medId, sold_qty: 497 },
    });
    assert.equal(oversell.status, 400);

    // Edit pending entry 4 -> 5 (total = 5 * 20 = 100)
    const edited = await req('PUT', `/api/owner/daily-sales/${entryId}`, {
      token: ownerToken,
      body: { sold_qty: 5 },
    });
    assert.equal(edited.status, 200);
    assert.equal(edited.json.entry.sold_qty, 5);
    assert.equal(edited.json.entry.stock_after_preview, 495);
    assert.equal(edited.json.entry.total_price, 100);

    // Register response includes pharmacy details for receipt printing
    const registerView = await req('GET', `/api/owner/daily-sales?date=${edited.json.entry.entry_date}`, {
      token: ownerToken,
    });
    assert.equal(registerView.status, 200);
    assert.ok(registerView.json.pharmacy.name);
    assert.ok(registerView.json.pharmacy.license_no);
    assert.equal(registerView.json.summary.totalAmount, 100);

    // Export CSV
    const csv = await req('GET', `/api/owner/daily-sales/export?date=${edited.json.entry.entry_date}`, {
      token: ownerToken,
    });
    assert.equal(csv.status, 200);
    assert.ok(csv.text.includes('Dolo 650 Register Test'));
    assert.ok(csv.text.includes('Total Amount'));

    // Sync now (same transactional routine used by 10:00 PM IST cron)
    const synced = await req('POST', '/api/owner/daily-sales/sync-now', {
      token: ownerToken,
      body: {},
    });
    assert.equal(synced.status, 200);
    assert.equal(synced.json.entriesSynced, 1);
    assert.equal(synced.json.unitsDeducted, 5);

    // Main medicine quantity is now 495!
    const medsAfter = await req('GET', '/api/owner/daily-sales/medicines', { token: ownerToken });
    const targetAfter = medsAfter.json.medicines.find((m) => m.id === medId);
    assert.equal(targetAfter.stock_qty, 495);
    assert.equal(targetAfter.pending_sold_qty, 0);
    assert.equal(targetAfter.available_qty, 495);

    // Synced entries are locked from edit/delete
    const editLocked = await req('PUT', `/api/owner/daily-sales/${entryId}`, {
      token: ownerToken,
      body: { sold_qty: 2 },
    });
    assert.equal(editLocked.status, 400);

    const delLocked = await req('DELETE', `/api/owner/daily-sales/${entryId}`, { token: ownerToken });
    assert.equal(delLocked.status, 400);

    // Multi-medicine single bill (3 different medicines in ONE grouped bill)
    const med2 = await req('POST', '/api/owner/medicines', {
      token: ownerToken,
      body: { name: 'Pan-D Multi Test', category: 'Capsule', quantity: 100, unit: 'Strips', mrp: 50, selling_price: 50 },
    });
    const med2Id = med2.json.medicine.id;
    const med3 = await req('POST', '/api/owner/medicines', {
      token: ownerToken,
      body: { name: 'Cough Syrup Multi Test', category: 'Syrup', quantity: 40, unit: 'Bottles', mrp: 80, selling_price: 80 },
    });
    const med3Id = med3.json.medicine.id;

    // Duplicate medicine oversell inside same bill must fail
    const dupOversell = await req('POST', '/api/owner/daily-sales/bill', {
      token: ownerToken,
      body: {
        items: [
          { medicine_id: med3Id, sold_qty: 25 },
          { medicine_id: med3Id, sold_qty: 20 },
        ],
      },
    });
    assert.equal(dupOversell.status, 400);

    // Valid 3-item bill: (5*20) + (2*50) + (1*80) = 100 + 100 + 80 = 280
    const multiBillRes = await req('POST', '/api/owner/daily-sales/bill', {
      token: ownerToken,
      body: {
        customer_name: 'Rohan Sharma',
        items: [
          { medicine_id: medId, sold_qty: 5 },
          { medicine_id: med2Id, sold_qty: 2 },
          { medicine_id: med3Id, sold_qty: 1 },
        ],
      },
    });
    assert.equal(multiBillRes.status, 201);
    const multiBill = multiBillRes.json.bill;
    assert.equal(multiBill.item_count, 3);
    assert.equal(multiBill.total_qty, 8);
    assert.equal(multiBill.total_amount, 280);
    assert.equal(multiBill.customer_name, 'Rohan Sharma');
    assert.ok(multiBill.bill_no.startsWith('PH-'));

    // GET daily-sales returns grouped `bills` containing this 3-item bill
    const listAfterMulti = await req('GET', `/api/owner/daily-sales?date=${multiBill.entry_date}`, {
      token: ownerToken,
    });
    const foundBill = listAfterMulti.json.bills.find((b) => b.bill_group_id === multiBill.bill_group_id);
    assert.ok(foundBill);
    assert.equal(foundBill.items.length, 3);
    assert.equal(foundBill.total_amount, 280);

    // Undo entire pending multi-item bill restores live stock
    const undoRes = await req('DELETE', `/api/owner/daily-sales/bill/${multiBill.bill_group_id}`, {
      token: ownerToken,
    });
    assert.equal(undoRes.status, 200);
    assert.equal(undoRes.json.removedCount, 3);

    const availRestored = await req('GET', '/api/owner/daily-sales/medicines', { token: ownerToken });
    assert.equal(availRestored.json.medicines.find((m) => m.id === med2Id).available_qty, 100);

    // Permanent delete disables owner access completely & clears Redis caches
    const del = await req('POST', '/api/owner/account/delete-request', {
      token: ownerToken,
      body: { reason: 'Testing permanent deletion' },
    });
    assert.equal(del.status, 200);

    const { cacheGet } = require('../src/config/redis');
    assert.equal(await cacheGet(`owner:profile:${createdPharmacy.id}`), null);
    assert.equal(await cacheGet(`owner:medicines:${createdPharmacy.id}`), null);
    assert.equal(await cacheGet(`public:pharmacy:${createdPharmacy.slug}`), null);
    assert.equal(await cacheGet(`public:medicines:${createdPharmacy.slug}`), null);

    const blockedAfterDelete = await req('GET', '/api/owner/dashboard', { token: ownerToken });
    assert.equal(blockedAfterDelete.status, 401);
  });

  test('Duplicate city-based slugs, Premium Domains CRUD, Plan gating & Admin Password verification', async () => {
    // 1. Verify 4 initial seeded random premium domains & availability check
    const initPrem = await req('GET', '/api/super-admin/premium-subdomains', { token: adminToken });
    assert.equal(initPrem.status, 200);
    assert.equal(initPrem.json.domains.length, 4);

    const checkCare = await req('GET', '/api/public/subdomain/check?slug=care');
    assert.equal(checkCare.status, 200);
    assert.equal(checkCare.json.available, true);
    assert.equal(checkCare.json.isPremium, true);

    // Admin deletes a seeded domain and adds a brand-new premium domain
    const delPrem = await req('DELETE', `/api/super-admin/premium-subdomains/${initPrem.json.domains[0].id}`, {
      token: adminToken,
    });
    assert.equal(delPrem.status, 200);

    const addPrem = await req('POST', '/api/super-admin/premium-subdomains', {
      token: adminToken,
      body: { slug: 'apollo', price: 2499, billing_cycle: 'YEARLY', notes: 'Top brand slug' },
    });
    assert.equal(addPrem.status, 201);
    assert.equal(addPrem.json.domain.slug, 'apollo');

    // 2. Duplicate pharmacy names generate city-based unique slugs
    const d1 = await req('POST', '/api/super-admin/pharmacies', {
      token: adminToken,
      body: {
        name: 'Gupta Medical Hall',
        ownerName: 'Gaurav',
        contactNo: '+91 9800000001',
        city: 'Jaipur',
        state: 'Rajasthan',
        email: 'gupta1@test.in',
        password: 'TempPassword@1',
        planCode: 'starter_99',
        planExpiresAt: new Date(Date.now() + 30 * 86400000).toISOString(),
      },
    });
    const d2 = await req('POST', '/api/super-admin/pharmacies', {
      token: adminToken,
      body: {
        name: 'Gupta Medical Hall',
        ownerName: 'Anil',
        contactNo: '+91 9800000002',
        city: 'Kota',
        state: 'Rajasthan',
        email: 'gupta2@test.in',
        password: 'TempPassword@1',
        planCode: 'starter_99',
      },
    });
    const d3 = await req('POST', '/api/super-admin/pharmacies', {
      token: adminToken,
      body: {
        name: 'Gupta Medical Hall',
        ownerName: 'Vikas',
        contactNo: '+91 9800000003',
        city: 'Kota',
        state: 'Rajasthan',
        email: 'gupta3@test.in',
        password: 'TempPassword@1',
        planCode: 'starter_99',
      },
    });
    assert.equal(d1.json.pharmacy.slug, 'gupta-medical-hall');
    assert.equal(d2.json.pharmacy.slug, 'gupta-medical-hall-kota');
    assert.equal(d3.json.pharmacy.slug, 'gupta-medical-hall-kota-2');

    // 3. Plan-based feature gating blocks Starter from Staff & Suppliers
    const sLogin = await req('POST', '/api/auth/login', {
      body: { loginId: 'gupta1@test.in', password: 'TempPassword@1' },
    });
    assert.equal(sLogin.status, 200);
    const sToken = sLogin.json.token;
    assert.equal(sLogin.json.access.planCode, 'starter_99');
    assert.equal(sLogin.json.access.enabledFeatures.includes('suppliers'), false);

    const blockedStaff = await req('GET', '/api/owner/staff', { token: sToken });
    assert.equal(blockedStaff.status, 403);
    assert.equal(blockedStaff.json.code, 'FEATURE_LOCKED');

    const blockedSuppliers = await req('GET', '/api/owner/suppliers', { token: sToken });
    assert.equal(blockedSuppliers.status, 403);
    assert.equal(blockedSuppliers.json.code, 'FEATURE_LOCKED');

    // 4. Admin plan feature update REQUIRES correct Super Admin password
    const wrongPwd = await req('PUT', '/api/super-admin/plans/starter_99', {
      token: adminToken,
      body: {
        name: 'Starter',
        price_monthly: 99,
        features: ['dashboard', 'medicines', 'suppliers'],
        adminPassword: 'WrongAdminPassword!',
      },
    });
    assert.equal(wrongPwd.status, 401);
    assert.equal(wrongPwd.json.code, 'INVALID_ADMIN_PASSWORD');

    // Still locked because password failed!
    const stillBlocked = await req('GET', '/api/owner/suppliers', { token: sToken });
    assert.equal(stillBlocked.status, 403);

    // Correct Super Admin password unlocks `suppliers` IMMEDIATELY across all starter_99 pharmacies!
    const rightPwd = await req('PUT', '/api/super-admin/plans/starter_99', {
      token: adminToken,
      body: {
        name: 'Starter',
        price_monthly: 99,
        features: ['dashboard', 'medicines', 'daily_sales', 'history', 'notifications', 'suppliers'],
        adminPassword: 'ChangeMe@123!',
      },
    });
    assert.equal(rightPwd.status, 200);

    const unlockedSuppliers = await req('GET', '/api/owner/suppliers', { token: sToken });
    assert.equal(unlockedSuppliers.status, 200);

    // 5. Admin overrides pharmacy public website template anytime
    const tplSwitch = await req('PATCH', `/api/super-admin/pharmacies/${d1.json.pharmacy.id}/template`, {
      token: adminToken,
      body: { templateId: 'compact_catalog' },
    });
    assert.equal(tplSwitch.status, 200);
    assert.equal(tplSwitch.json.pharmacy.storefront_template, 'compact_catalog');
  });

  test('Clinic & Medical Labs vertical: strict isolation, plan gating, Sun-Sat timings, bookings & manual payments', async () => {
    // 1. Public clinic inquiry stays strictly separate from pharmacy inquiries
    const cInq = await req('POST', '/api/public/clinic-inquiries', {
      body: {
        clinic_name: 'City Care Diagnostics',
        entity_type: 'LAB',
        owner_name: 'Dr. Neha Sharma',
        contact_no: '+91 9829554433',
        city: 'Jaipur',
        state: 'Rajasthan',
        plan_name: 'Clinic Growth',
        billing_cycle: 'Monthly',
        plan_price: '₹299/mo',
      },
    });
    assert.equal(cInq.status, 201);

    const pharmaInqs = await req('GET', '/api/super-admin/inquiries', { token: adminToken });
    assert.equal(pharmaInqs.json.inquiries.some((i) => i.pharmacy_name === 'City Care Diagnostics'), false);

    const clinicInqs = await req('GET', '/api/super-admin/clinic/inquiries', { token: adminToken });
    assert.equal(clinicInqs.status, 200);
    assert.equal(clinicInqs.json.inquiries.some((i) => i.clinic_name === 'City Care Diagnostics'), true);

    // 2. Slug collision across Pharmacy & Clinic is blocked
    const dupSlug = await req('POST', '/api/super-admin/clinic/clinics', {
      token: adminToken,
      body: {
        name: 'Conflict Lab',
        entityType: 'LAB',
        ownerName: 'Dr. Test',
        contactNo: '+91 9811112222',
        city: 'Jaipur',
        state: 'Rajasthan',
        email: 'conflict@lab.in',
        password: 'ClinicPass@1',
        customSlug: 'gupta-medical-hall', // Already used by pharmacy!
      },
    });
    assert.equal(dupSlug.status, 409);

    // 3. Create Clinic on Basic plan (services + timings + dashboard only)
    const createdC = await req('POST', '/api/super-admin/clinic/clinics', {
      token: adminToken,
      body: {
        name: 'City Care Diagnostics',
        entityType: 'BOTH',
        ownerName: 'Dr. Neha Sharma',
        contactNo: '+91 9829554433',
        city: 'Jaipur',
        state: 'Rajasthan',
        email: 'neha@citycarelab.in',
        password: 'ClinicPass@1',
        planCode: 'clinic_basic',
        planExpiresAt: new Date(Date.now() + 30 * 86400000).toISOString(),
      },
    });
    assert.equal(createdC.status, 201);
    const clinic = createdC.json.clinic;

    // 4. Cross-portal login MUST fail (403 WRONG_PORTAL)
    const wrongPortal = await req('POST', '/api/auth/login', {
      body: { portal: 'owner', loginId: 'neha@citycarelab.in', password: 'ClinicPass@1' },
    });
    assert.equal(wrongPortal.status, 403);
    assert.equal(wrongPortal.json.code, 'WRONG_PORTAL');

    // Valid Clinic portal login succeeds
    const cLogin = await req('POST', '/api/auth/login', {
      body: { portal: 'clinic_owner', loginId: 'neha@citycarelab.in', password: 'ClinicPass@1' },
    });
    assert.equal(cLogin.status, 200);
    assert.equal(cLogin.json.user.role, 'clinic_owner');
    const cToken = cLogin.json.token;

    // Clinic token CANNOT access Pharmacy owner endpoints
    const crossApi = await req('GET', '/api/owner/profile', { token: cToken });
    assert.equal(crossApi.status, 403);

    // 5. Plan gating blocks online bookings, staff & payments on clinic_basic
    assert.equal((await req('GET', '/api/clinic/staff', { token: cToken })).status, 403);
    assert.equal((await req('GET', '/api/clinic/payments', { token: cToken })).status, 403);

    // Admin upgrades clinic_basic features -> wrong password fails (401)
    const badPwd = await req('PUT', '/api/super-admin/clinic/plans/clinic_basic', {
      token: adminToken,
      body: { name: 'Clinic Basic', price_monthly: 149, features: ['dashboard', 'services', 'timings', 'whatsapp_button', 'online_booking', 'payments', 'staff_management'], adminPassword: 'wrong' },
    });
    assert.equal(badPwd.status, 401);

    // Correct password unlocks all features immediately
    const goodPwd = await req('PUT', '/api/super-admin/clinic/plans/clinic_basic', {
      token: adminToken,
      body: { name: 'Clinic Basic', price_monthly: 149, features: ['dashboard', 'services', 'timings', 'whatsapp_button', 'online_booking', 'payments', 'staff_management'], adminPassword: 'ChangeMe@123!' },
    });
    assert.equal(goodPwd.status, 200);

    // 6. Profile + WhatsApp, Services with price, Sun-Sat timings, Subdomain release, Public booking & Manual payment add/edit
    await req('PUT', '/api/clinic/profile', {
      token: cToken,
      body: {
        address: '45 MI Road',
        registration_no: 'LAB-RJ-2026-09',
        whatsapp_number: '919829554433',
      },
    });
    const svc = await req('POST', '/api/clinic/services', {
      token: cToken,
      body: { name: 'Complete Blood Count (CBC)', category: 'Blood Test', price: 350, duration_mins: 15 },
    });
    assert.equal(svc.status, 201);

    // Bulk import clinic services & lab tests + verify serviceDistribution donut data
    const bulkSvc = await req('POST', '/api/clinic/services/bulk-import', {
      token: cToken,
      body: {
        services: [
          { name: 'Lipid Profile', category: 'Pathology', price: 550, duration_mins: 15 },
          { name: 'Chest X-Ray', category: 'Radiology', price: 450, duration_mins: 20 },
          { name: 'Doctor Consultation', category: 'Consultation', price: 300, duration_mins: 15 },
        ],
      },
    });
    assert.equal(bulkSvc.status, 201);
    assert.equal(bulkSvc.json.importedCount, 3);

    const cDash = await req('GET', '/api/clinic/dashboard', { token: cToken });
    assert.equal(cDash.status, 200);
    assert.equal(cDash.json.stats.totalServices, 4);
    assert.ok(Array.isArray(cDash.json.serviceDistribution));
    assert.equal(cDash.json.serviceDistribution.length, 4);

    const timings = await req('GET', '/api/clinic/timings', { token: cToken });
    assert.equal(timings.json.timings.length, 7);

    const release = await req('POST', `/api/super-admin/clinic/clinics/${clinic.id}/subdomain`, {
      token: adminToken,
      body: { action: 'RELEASE' },
    });
    assert.equal(release.status, 200);

    // Public clinic storefront + online booking submission
    const pubClinic = await req('GET', `/api/public/clinic-storefront/${clinic.slug}`);
    assert.equal(pubClinic.status, 200);
    assert.equal(pubClinic.json.clinic.whatsappNumber, '919829554433');
    assert.equal(pubClinic.json.services.length, 4);
    assert.equal(pubClinic.json.timings.length, 7);

    const booking = await req('POST', `/api/public/clinic-storefront/${clinic.slug}/bookings`, {
      body: {
        service_id: svc.json.service.id,
        patient_name: 'Ramesh Kumar',
        patient_phone: '+91 9829000011',
        booking_date: new Date().toISOString().slice(0, 10),
        booking_slot: 'Morning (9 AM – 12 PM)',
      },
    });
    assert.equal(booking.status, 201);
    assert.ok(booking.json.booking.booking_no.startsWith('BK-'));

    // Manual payment record add + edit
    const pay = await req('POST', '/api/clinic/payments', {
      token: cToken,
      body: {
        patient_name: 'Ramesh Kumar',
        service_name: 'Complete Blood Count (CBC)',
        amount: 350,
        payment_mode: 'UPI',
        status: 'PENDING',
      },
    });
    assert.equal(pay.status, 201);

    const editedPay = await req('PUT', `/api/clinic/payments/${pay.json.payment.id}`, {
      token: cToken,
      body: { status: 'PAID', amount: 300 },
    });
    assert.equal(editedPay.status, 200);
    assert.equal(editedPay.json.payment.status, 'PAID');
    assert.equal(editedPay.json.payment.amount, 300);
  });
});
