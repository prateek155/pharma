const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const env = require('../config/env');
const { getPool, query, withTransaction } = require('../config/neon');
const { slugifyPharmacyName } = require('../config/crypto');
const {
  DEFAULT_PLANS,
  VALID_TEMPLATE_IDS,
  sanitizeFeatureList,
} = require('../config/featureRegistry');
const { getISOWeekInfo, getWeeksInMonth } = require('../services/weekUtils');
const { createMockStore } = require('./mockStore');

const useMock = () => !getPool() && env.useMockStore;
let mockInstance = null;
function getMock() {
  if (!mockInstance) {
    mockInstance = createMockStore();
  }
  return mockInstance;
}

function sanitizeUser(u) {
  if (!u) return null;
  const { password_hash, ...safe } = u;
  return safe;
}

// ============================================================================
// AUDIT LOGS
// ============================================================================
async function logAudit({
  pharmacyId = null,
  actorId = null,
  actorRole = 'system',
  actorName = 'System',
  action,
  entityType,
  entityId = null,
  description,
  metadata = {},
  ipAddress = null,
}) {
  if (useMock()) {
    const { state, uuid } = getMock();
    const entry = {
      id: uuid(),
      pharmacy_id: pharmacyId,
      actor_id: actorId,
      actor_role: actorRole,
      actor_name: actorName,
      action,
      entity_type: entityType,
      entity_id: entityId ? String(entityId) : null,
      description,
      metadata,
      ip_address: ipAddress,
      created_at: new Date().toISOString(),
    };
    state.audit_logs.unshift(entry);
    return entry;
  }

  const res = await query(
    `INSERT INTO audit_logs
       (pharmacy_id, actor_id, actor_role, actor_name, action, entity_type, entity_id, description, metadata, ip_address)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9::jsonb,$10)
     RETURNING *`,
    [
      pharmacyId,
      actorId,
      actorRole,
      actorName,
      action,
      entityType,
      entityId ? String(entityId) : null,
      description,
      JSON.stringify(metadata || {}),
      ipAddress,
    ]
  );
  return res.rows[0];
}

async function listAuditLogs({ pharmacyId = null, action = null, search = null, sort = 'desc', limit = 100 }) {
  const safeLimit = Math.min(Math.max(Number(limit) || 100, 1), 500);
  const sortDir = String(sort).toLowerCase() === 'asc' ? 'ASC' : 'DESC';
  if (useMock()) {
    const { state } = getMock();
    return state.audit_logs
      .filter((log) => {
        if (pharmacyId && log.pharmacy_id !== pharmacyId) return false;
        if (action && log.action !== action) return false;
        if (search) {
          const q = search.toLowerCase();
          const hit =
            (log.description || '').toLowerCase().includes(q) ||
            (log.actor_name || '').toLowerCase().includes(q) ||
            (log.action || '').toLowerCase().includes(q);
          if (!hit) return false;
        }
        return true;
      })
      .sort((a, b) => {
        const ta = new Date(a.created_at).getTime();
        const tb = new Date(b.created_at).getTime();
        return sortDir === 'ASC' ? ta - tb : tb - ta;
      })
      .slice(0, safeLimit);
  }

  const clauses = [];
  const params = [];
  if (pharmacyId) {
    params.push(pharmacyId);
    clauses.push(`a.pharmacy_id = $${params.length}`);
  }
  if (action) {
    params.push(action);
    clauses.push(`a.action = $${params.length}`);
  }
  if (search) {
    params.push(`%${search}%`);
    clauses.push(`(a.description ILIKE $${params.length} OR a.actor_name ILIKE $${params.length} OR a.action ILIKE $${params.length})`);
  }
  params.push(safeLimit);
  const where = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
  const res = await query(
    `SELECT a.*, p.name AS pharmacy_name
       FROM audit_logs a
       LEFT JOIN pharmacies p ON p.id = a.pharmacy_id
       ${where}
       ORDER BY a.created_at ${sortDir}
       LIMIT $${params.length}`,
    params
  );
  return res.rows;
}

async function listAuditLogsPaginated({
  pharmacyId = null,
  action = null,
  search = null,
  sort = 'desc',
  page = 1,
  limit = 20,
} = {}) {
  const safeLimit = [20, 50].includes(Number(limit)) ? Number(limit) : Math.min(Math.max(Number(limit) || 20, 1), 100);
  const safePage = Math.max(Number(page) || 1, 1);
  const offset = (safePage - 1) * safeLimit;
  const sortDir = String(sort).toLowerCase() === 'asc' ? 'ASC' : 'DESC';

  if (useMock()) {
    const filtered = getMock().state.audit_logs
      .filter((log) => {
        if (pharmacyId && log.pharmacy_id !== pharmacyId) return false;
        if (action && log.action !== action) return false;
        if (search) {
          const q = search.toLowerCase();
          const hit =
            (log.description || '').toLowerCase().includes(q) ||
            (log.actor_name || '').toLowerCase().includes(q) ||
            (log.action || '').toLowerCase().includes(q);
          if (!hit) return false;
        }
        return true;
      })
      .sort((a, b) => {
        const ta = new Date(a.created_at).getTime();
        const tb = new Date(b.created_at).getTime();
        return sortDir === 'ASC' ? ta - tb : tb - ta;
      });
    const total = filtered.length;
    return {
      logs: filtered.slice(offset, offset + safeLimit),
      pagination: {
        page: safePage,
        limit: safeLimit,
        total,
        totalPages: Math.max(1, Math.ceil(total / safeLimit)),
      },
    };
  }

  const clauses = [];
  const params = [];
  if (pharmacyId) {
    params.push(pharmacyId);
    clauses.push(`a.pharmacy_id = $${params.length}`);
  }
  if (action) {
    params.push(action);
    clauses.push(`a.action = $${params.length}`);
  }
  if (search) {
    params.push(`%${search}%`);
    clauses.push(`(a.description ILIKE $${params.length} OR a.actor_name ILIKE $${params.length} OR a.action ILIKE $${params.length})`);
  }
  const where = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
  const countRes = await query(`SELECT COUNT(*)::int AS total FROM audit_logs a ${where}`, params);
  const total = countRes.rows[0]?.total || 0;

  params.push(safeLimit, offset);
  const res = await query(
    `SELECT a.*, p.name AS pharmacy_name
       FROM audit_logs a
       LEFT JOIN pharmacies p ON p.id = a.pharmacy_id
       ${where}
       ORDER BY a.created_at ${sortDir}
       LIMIT $${params.length - 1} OFFSET $${params.length}`,
    params
  );

  return {
    logs: res.rows,
    pagination: {
      page: safePage,
      limit: safeLimit,
      total,
      totalPages: Math.max(1, Math.ceil(total / safeLimit)),
    },
  };
}

// ============================================================================
// USERS & AUTH
// ============================================================================
async function findUserByLoginIdOrEmail(identifier) {
  const normalized = String(identifier || '').trim().toLowerCase();
  if (!normalized) return null;
  if (useMock()) {
    const { state } = getMock();
    return (
      state.users.find(
        (u) =>
          (u.login_id && u.login_id.toLowerCase() === normalized) ||
          (u.email && u.email.toLowerCase() === normalized)
      ) || null
    );
  }
  const res = await query(
    `SELECT * FROM users WHERE LOWER(login_id) = $1 OR LOWER(email) = $1 LIMIT 1`,
    [normalized]
  );
  return res.rows[0] || null;
}

async function findUserById(userId) {
  if (useMock()) {
    return getMock().state.users.find((u) => u.id === userId) || null;
  }
  const res = await query('SELECT * FROM users WHERE id = $1 LIMIT 1', [userId]);
  return res.rows[0] || null;
}

async function findUserByFirebaseUid(uid) {
  if (useMock()) {
    return getMock().state.users.find((u) => u.firebase_uid === uid) || null;
  }
  const res = await query('SELECT * FROM users WHERE firebase_uid = $1 LIMIT 1', [uid]);
  return res.rows[0] || null;
}

async function markUserLogin(userId) {
  const now = new Date().toISOString();
  if (useMock()) {
    const user = getMock().state.users.find((u) => u.id === userId);
    if (user) user.last_login_at = now;
    return;
  }
  await query('UPDATE users SET last_login_at = NOW(), updated_at = NOW() WHERE id = $1', [userId]);
}

async function updateUserPassword(userId, newPasswordPlain) {
  const passwordHash = await bcrypt.hash(newPasswordPlain, 12);
  const now = new Date().toISOString();
  if (useMock()) {
    const user = getMock().state.users.find((u) => u.id === userId);
    if (!user) return null;
    user.password_hash = passwordHash;
    user.must_change_password = false;
    user.password_change_deadline = null;
    user.password_changed_at = now;
    user.updated_at = now;
    return sanitizeUser(user);
  }
  const res = await query(
    `UPDATE users
        SET password_hash = $1,
            must_change_password = FALSE,
            password_change_deadline = NULL,
            password_changed_at = NOW(),
            updated_at = NOW()
      WHERE id = $2
      RETURNING *`,
    [passwordHash, userId]
  );
  return sanitizeUser(res.rows[0]);
}

async function listAllUsers() {
  if (useMock()) {
    const { state } = getMock();
    return state.users.map((u) => {
      const pharma = u.pharmacy_id ? state.pharmacies.find((p) => p.id === u.pharmacy_id) : null;
      return {
        ...sanitizeUser(u),
        pharmacy_name: pharma?.name || null,
        pharmacy_city: pharma?.city || null,
        pharmacy_slug: pharma?.slug || null,
        profile_completed: pharma?.profile_completed ?? null,
        subdomain_status: pharma?.subdomain_status ?? null,
      };
    });
  }
  const res = await query(
    `SELECT u.id, u.firebase_uid, u.login_id, u.email, u.full_name, u.phone, u.role,
            u.pharmacy_id, u.must_change_password, u.password_change_deadline,
            u.password_changed_at, u.is_active, u.last_login_at, u.created_at,
            p.name AS pharmacy_name, p.city AS pharmacy_city, p.slug AS pharmacy_slug,
            p.profile_completed, p.subdomain_status
       FROM users u
       LEFT JOIN pharmacies p ON p.id = u.pharmacy_id
       ORDER BY u.created_at DESC`
  );
  return res.rows;
}

async function listAllUsersPaginated({
  page = 1,
  limit = 20,
  role = '',
  passwordGate = '',
  search = '',
} = {}) {
  const all = await listAllUsers();
  const summary = {
    totalUsers: all.length,
    superAdmins: all.filter((u) => u.role === 'super_admin').length,
    pharmacyOwners: all.filter((u) => u.role === 'owner').length,
    pendingPasswordGate: all.filter((u) => u.must_change_password === true).length,
  };

  const q = String(search || '').trim().toLowerCase();
  const filtered = all.filter((u) => {
    if (role && u.role !== role) return false;
    if (passwordGate === 'pending' && u.must_change_password !== true) return false;
    if (passwordGate === 'ok' && u.must_change_password === true) return false;
    if (q) {
      const hit =
        String(u.full_name || '').toLowerCase().includes(q) ||
        String(u.login_id || '').toLowerCase().includes(q) ||
        String(u.email || '').toLowerCase().includes(q) ||
        String(u.pharmacy_name || '').toLowerCase().includes(q) ||
        String(u.pharmacy_city || '').toLowerCase().includes(q);
      if (!hit) return false;
    }
    return true;
  });

  const safeLimit = [20, 50].includes(Number(limit)) ? Number(limit) : Math.min(Math.max(Number(limit) || 20, 1), 100);
  const safePage = Math.max(Number(page) || 1, 1);
  const total = filtered.length;
  const offset = (safePage - 1) * safeLimit;

  return {
    users: filtered.slice(offset, offset + safeLimit),
    summary,
    pagination: {
      page: safePage,
      limit: safeLimit,
      total,
      totalPages: Math.max(1, Math.ceil(total / safeLimit)),
    },
  };
}

async function createPasswordResetRequest(userId) {
  const rawToken = crypto.randomBytes(24).toString('hex');
  const tokenHash = crypto.createHash('sha256').update(rawToken).digest('hex');
  const expiresAt = new Date(Date.now() + 30 * 60 * 1000).toISOString();

  if (useMock()) {
    const { state, uuid } = getMock();
    state.password_reset_requests.push({
      id: uuid(),
      user_id: userId,
      token_hash: tokenHash,
      expires_at: expiresAt,
      used_at: null,
      created_at: new Date().toISOString(),
    });
    return { rawToken, expiresAt };
  }

  await query(
    `INSERT INTO password_reset_requests (user_id, token_hash, expires_at)
     VALUES ($1, $2, $3)`,
    [userId, tokenHash, expiresAt]
  );
  return { rawToken, expiresAt };
}

async function consumePasswordResetToken(rawToken, newPassword) {
  const tokenHash = crypto.createHash('sha256').update(String(rawToken || '')).digest('hex');
  const nowMs = Date.now();

  if (useMock()) {
    const { state } = getMock();
    const req = state.password_reset_requests.find(
      (r) => r.token_hash === tokenHash && !r.used_at && new Date(r.expires_at).getTime() > nowMs
    );
    if (!req) return null;
    req.used_at = new Date().toISOString();
    return updateUserPassword(req.user_id, newPassword);
  }

  const res = await query(
    `SELECT * FROM password_reset_requests
      WHERE token_hash = $1 AND used_at IS NULL AND expires_at > NOW()
      LIMIT 1`,
    [tokenHash]
  );
  if (res.rowCount === 0) return null;
  const req = res.rows[0];
  await query('UPDATE password_reset_requests SET used_at = NOW() WHERE id = $1', [req.id]);
  return updateUserPassword(req.user_id, newPassword);
}

// ============================================================================
// PHARMACIES
// ============================================================================
async function createPharmacyWithOwner({
  name,
  ownerName,
  contactNo,
  city,
  stateName,
  email = null,
  loginId = null,
  password,
  firebaseUid = null,
  createdBy = null,
  planCode = 'starter_99',
  planExpiresAt = null,
  customSlug = null,
  isPremiumSlug = false,
}) {
  const passwordHash = await bcrypt.hash(password, 12);
  const normalizedEmail = String(email || loginId || '').trim().toLowerCase();
  const normalizedLogin = normalizedEmail;
  const deadline = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
  const cleanPlanCode = String(planCode || 'starter_99').trim().toLowerCase();
  const defaultExpiry = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString();
  const resolvedExpiry = planExpiresAt ? new Date(planExpiresAt).toISOString() : defaultExpiry;

  if (useMock()) {
    const { state, uuid, uniqueSlug } = getMock();
    if (
      state.users.some(
        (u) =>
          u.login_id.toLowerCase() === normalizedLogin ||
          (u.email && u.email.toLowerCase() === normalizedEmail)
      )
    ) {
      const err = new Error('An account with this email already exists.');
      err.statusCode = 409;
      throw err;
    }
    const desiredSlug = customSlug ? slugifyPharmacyName(customSlug) : null;
    if (desiredSlug && state.pharmacies.some((p) => p.slug === desiredSlug)) {
      const err = new Error(`Subdomain "${desiredSlug}" is already taken.`);
      err.statusCode = 409;
      throw err;
    }
    const pharmacy = {
      id: uuid(),
      name: name.trim(),
      slug: desiredSlug || uniqueSlug(name, city),
      owner_name: ownerName.trim(),
      contact_no: contactNo.trim(),
      email: normalizedEmail,
      address: null,
      city: city.trim(),
      state: stateName.trim(),
      pincode: null,
      shop_registration_no: null,
      license_no: null,
      license_doc_id: null,
      shop_photo_doc_id: null,
      pharmacist_photo_doc_id: null,
      whatsapp_number: null,
      whatsapp_message: null,
      storefront_template: 'classic_blue',
      plan_code: cleanPlanCode,
      plan_expires_at: resolvedExpiry,
      is_premium_slug: Boolean(isPremiumSlug),
      app_notifications_enabled: true,
      whatsapp_notifications_enabled: false,
      profile_completed: false,
      profile_completed_at: null,
      subdomain_status: 'PENDING',
      subdomain_released_at: null,
      subdomain_released_by: null,
      is_active: true,
      created_by: createdBy,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    const owner = {
      id: uuid(),
      firebase_uid: firebaseUid,
      login_id: normalizedLogin,
      email: normalizedEmail,
      password_hash: passwordHash,
      full_name: ownerName.trim(),
      phone: contactNo.trim(),
      role: 'owner',
      pharmacy_id: pharmacy.id,
      must_change_password: true,
      password_change_deadline: deadline,
      password_changed_at: null,
      is_active: true,
      last_login_at: null,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.pharmacies.unshift(pharmacy);
    state.users.push(owner);
    return { pharmacy, owner: sanitizeUser(owner) };
  }

  return withTransaction(async (client) => {
    let slug = null;
    const isTakenAcross = async (candidate) => {
      const p = await client.query('SELECT 1 FROM pharmacies WHERE slug = $1 LIMIT 1', [candidate]);
      if (p.rowCount > 0) return true;
      const c = await client.query('SELECT 1 FROM clinics WHERE slug = $1 LIMIT 1', [candidate]);
      return c.rowCount > 0;
    };
    if (customSlug) {
      const cleaned = slugifyPharmacyName(customSlug);
      if (await isTakenAcross(cleaned)) {
        const err = new Error(`Subdomain "${cleaned}" is already taken.`);
        err.statusCode = 409;
        throw err;
      }
      slug = cleaned;
    } else {
      const baseSlug = slugifyPharmacyName(name) || 'pharmacy';
      if (!(await isTakenAcross(baseSlug))) {
        slug = baseSlug;
      } else {
        const citySlug = slugifyPharmacyName(city || '');
        const cityCandidate = citySlug ? `${baseSlug}-${citySlug}` : baseSlug;
        if (citySlug && !(await isTakenAcross(cityCandidate))) {
          slug = cityCandidate;
        } else {
          let counter = 2;
          while (await isTakenAcross(`${cityCandidate}-${counter}`)) {
            counter++;
          }
          slug = `${cityCandidate}-${counter}`;
        }
      }
    }

    const pharmaRes = await client.query(
      `INSERT INTO pharmacies (name, slug, owner_name, contact_no, email, city, state, created_by, plan_code, plan_expires_at, is_premium_slug)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)
       RETURNING *`,
      [
        name.trim(),
        slug,
        ownerName.trim(),
        contactNo.trim(),
        normalizedEmail,
        city.trim(),
        stateName.trim(),
        createdBy,
        cleanPlanCode,
        resolvedExpiry,
        Boolean(isPremiumSlug),
      ]
    );
    const pharmacy = pharmaRes.rows[0];

    const userRes = await client.query(
      `INSERT INTO users
         (firebase_uid, login_id, email, password_hash, full_name, phone, role, pharmacy_id, must_change_password, password_change_deadline)
       VALUES ($1,$2,$3,$4,$5,$6,'owner',$7,TRUE,$8)
       RETURNING *`,
      [firebaseUid, normalizedLogin, normalizedEmail, passwordHash, ownerName.trim(), contactNo.trim(), pharmacy.id, deadline]
    );

    return { pharmacy, owner: sanitizeUser(userRes.rows[0]) };
  });
}

async function listPharmacies() {
  if (useMock()) {
    const { state } = getMock();
    return state.pharmacies.map((p) => {
      const owner = state.users.find((u) => u.pharmacy_id === p.id && u.role === 'owner');
      const medCount = state.medicines.filter((m) => m.pharmacy_id === p.id && m.is_active).length;
      return {
        ...p,
        owner_login_id: owner?.login_id || null,
        must_change_password: owner?.must_change_password ?? false,
        password_change_deadline: owner?.password_change_deadline || null,
        medicine_count: medCount,
        public_url: `https://${p.slug}.${env.appDomain}`,
      };
    });
  }
  const res = await query(
    `SELECT p.*,
            u.login_id AS owner_login_id,
            u.must_change_password,
            u.password_change_deadline,
            (SELECT COUNT(*)::int FROM medicines m WHERE m.pharmacy_id = p.id AND m.is_active = TRUE) AS medicine_count
       FROM pharmacies p
       LEFT JOIN LATERAL (
         SELECT login_id, must_change_password, password_change_deadline
           FROM users
          WHERE pharmacy_id = p.id AND role = 'owner'
          ORDER BY created_at ASC
          LIMIT 1
       ) u ON TRUE
       ORDER BY p.created_at DESC`
  );
  return res.rows.map((p) => ({
    ...p,
    public_url: `https://${p.slug}.${env.appDomain}`,
  }));
}

async function listPharmaciesPaginated({
  page = 1,
  limit = 20,
  state = '',
  city = '',
  status = '',
  search = '',
  sortBy = 'created_at',
  sortDir = 'desc',
} = {}) {
  const all = await listPharmacies();
  const summary = {
    totalPharmacies: all.length,
    activeSubdomains: all.filter((p) => p.subdomain_status === 'ACTIVE').length,
    pendingSetup: all.filter(
      (p) => p.subdomain_status === 'PENDING' || p.subdomain_status === 'READY'
    ).length,
    suspended: all.filter((p) => p.subdomain_status === 'SUSPENDED').length,
  };

  const states = [...new Set(all.map((p) => p.state).filter(Boolean))].sort((a, b) => a.localeCompare(b));
  const cities = [
    ...new Set(
      all
        .filter((p) => !state || String(p.state).toLowerCase() === String(state).toLowerCase())
        .map((p) => p.city)
        .filter(Boolean)
    ),
  ].sort((a, b) => a.localeCompare(b));

  const q = String(search || '').trim().toLowerCase();
  const statusNorm = String(status || '').trim().toUpperCase();
  const filtered = all.filter((p) => {
    if (statusNorm === 'ACTIVE' && p.subdomain_status !== 'ACTIVE') return false;
    if (statusNorm === 'PENDING' && p.subdomain_status !== 'PENDING' && p.subdomain_status !== 'READY') return false;
    if (statusNorm === 'SUSPENDED' && p.subdomain_status !== 'SUSPENDED') return false;
    if (state && String(p.state || '').toLowerCase() !== String(state).toLowerCase()) return false;
    if (city && String(p.city || '').toLowerCase() !== String(city).toLowerCase()) return false;
    if (q) {
      const hit =
        String(p.name || '').toLowerCase().includes(q) ||
        String(p.owner_name || '').toLowerCase().includes(q) ||
        String(p.city || '').toLowerCase().includes(q) ||
        String(p.state || '').toLowerCase().includes(q) ||
        String(p.slug || '').toLowerCase().includes(q);
      if (!hit) return false;
    }
    return true;
  });

  const dir = String(sortDir).toLowerCase() === 'asc' ? 1 : -1;
  filtered.sort((a, b) => {
    if (sortBy === 'state') {
      const cmp = String(a.state || '').localeCompare(String(b.state || ''));
      return cmp !== 0 ? cmp * dir : String(a.city || '').localeCompare(String(b.city || '')) * dir;
    }
    if (sortBy === 'city') {
      const cmp = String(a.city || '').localeCompare(String(b.city || ''));
      return cmp !== 0 ? cmp * dir : String(a.name || '').localeCompare(String(b.name || '')) * dir;
    }
    if (sortBy === 'name') {
      return String(a.name || '').localeCompare(String(b.name || '')) * dir;
    }
    return (new Date(a.created_at).getTime() - new Date(b.created_at).getTime()) * dir;
  });

  const safeLimit = [20, 50].includes(Number(limit)) ? Number(limit) : Math.min(Math.max(Number(limit) || 20, 1), 100);
  const safePage = Math.max(Number(page) || 1, 1);
  const total = filtered.length;
  const offset = (safePage - 1) * safeLimit;

  return {
    pharmacies: filtered.slice(offset, offset + safeLimit),
    summary,
    pagination: {
      page: safePage,
      limit: safeLimit,
      total,
      totalPages: Math.max(1, Math.ceil(total / safeLimit)),
    },
    filters: { states, cities },
  };
}

async function getPharmacyById(id) {
  if (useMock()) {
    return getMock().state.pharmacies.find((p) => p.id === id) || null;
  }
  const res = await query('SELECT * FROM pharmacies WHERE id = $1 LIMIT 1', [id]);
  return res.rows[0] || null;
}

async function getPharmacyBySlug(slug) {
  const clean = String(slug || '').trim().toLowerCase();
  if (useMock()) {
    return getMock().state.pharmacies.find((p) => p.slug.toLowerCase() === clean) || null;
  }
  const res = await query('SELECT * FROM pharmacies WHERE LOWER(slug) = $1 LIMIT 1', [clean]);
  return res.rows[0] || null;
}

async function updatePharmacyProfile(pharmacyId, data) {
  const safeTemplate =
    data.storefront_template && VALID_TEMPLATE_IDS.has(data.storefront_template)
      ? data.storefront_template
      : undefined;

  if (useMock()) {
    const p = getMock().state.pharmacies.find((x) => x.id === pharmacyId);
    if (!p) return null;
    if (data.email !== undefined) p.email = data.email;
    if (data.address !== undefined) p.address = data.address;
    if (data.pincode !== undefined) p.pincode = data.pincode;
    if (data.shop_registration_no !== undefined) p.shop_registration_no = data.shop_registration_no;
    if (data.license_no !== undefined) p.license_no = data.license_no;
    if (data.license_holder_name !== undefined) p.license_holder_name = data.license_holder_name || null;
    if (data.license_type !== undefined) p.license_type = data.license_type || null;
    if (data.issuing_authority !== undefined) p.issuing_authority = data.issuing_authority || null;
    if (data.license_issue_date !== undefined) p.license_issue_date = data.license_issue_date || null;
    if (data.license_valid_until !== undefined) p.license_valid_until = data.license_valid_until || null;
    if (data.pharmacist_name !== undefined) p.pharmacist_name = data.pharmacist_name || null;
    if (data.pharmacist_qualification !== undefined) p.pharmacist_qualification = data.pharmacist_qualification || null;
    if (data.pharmacist_reg_no !== undefined) p.pharmacist_reg_no = data.pharmacist_reg_no || null;
    if (data.pharmacist_authority !== undefined) p.pharmacist_authority = data.pharmacist_authority || null;
    if (data.pharmacist_status !== undefined) p.pharmacist_status = data.pharmacist_status || 'Currently Appointed';
    if (data.license_doc_id !== undefined) p.license_doc_id = data.license_doc_id;
    if (data.shop_photo_doc_id !== undefined) p.shop_photo_doc_id = data.shop_photo_doc_id;
    if (data.pharmacist_photo_doc_id !== undefined) p.pharmacist_photo_doc_id = data.pharmacist_photo_doc_id;
    if (data.whatsapp_number !== undefined) p.whatsapp_number = data.whatsapp_number || null;
    if (data.whatsapp_message !== undefined) p.whatsapp_message = data.whatsapp_message || null;
    if (safeTemplate !== undefined) p.storefront_template = safeTemplate;
    if (data.app_notifications_enabled !== undefined) {
      p.app_notifications_enabled = Boolean(data.app_notifications_enabled);
    }
    if (data.whatsapp_notifications_enabled !== undefined) {
      p.whatsapp_notifications_enabled = Boolean(data.whatsapp_notifications_enabled);
    }

    // Pharmacist photo is COMPULSORY; License & Registration docs are optional.
    const ready =
      Boolean(p.email && String(p.email).trim()) &&
      Boolean(p.license_no && String(p.license_no).trim()) &&
      Boolean(p.shop_registration_no && String(p.shop_registration_no).trim()) &&
      Boolean(p.pharmacist_photo_doc_id);

    if (ready && !p.profile_completed) {
      p.profile_completed = true;
      p.profile_completed_at = new Date().toISOString();
      if (p.subdomain_status === 'PENDING') p.subdomain_status = 'READY';
    }
    p.updated_at = new Date().toISOString();

    // Sync owner email
    if (data.email) {
      const owner = getMock().state.users.find((u) => u.pharmacy_id === pharmacyId && u.role === 'owner');
      if (owner) owner.email = String(data.email).toLowerCase();
    }
    return p;
  }

  const existing = await getPharmacyById(pharmacyId);
  if (!existing) return null;
  const merged = {
    email: data.email ?? existing.email,
    address: data.address ?? existing.address,
    pincode: data.pincode ?? existing.pincode,
    shop_registration_no: data.shop_registration_no ?? existing.shop_registration_no,
    license_no: data.license_no ?? existing.license_no,
    license_holder_name: data.license_holder_name !== undefined ? data.license_holder_name || null : existing.license_holder_name || null,
    license_type: data.license_type !== undefined ? data.license_type || null : existing.license_type || null,
    issuing_authority: data.issuing_authority !== undefined ? data.issuing_authority || null : existing.issuing_authority || null,
    license_issue_date: data.license_issue_date !== undefined ? data.license_issue_date || null : existing.license_issue_date || null,
    license_valid_until: data.license_valid_until !== undefined ? data.license_valid_until || null : existing.license_valid_until || null,
    pharmacist_name: data.pharmacist_name !== undefined ? data.pharmacist_name || null : existing.pharmacist_name || null,
    pharmacist_qualification: data.pharmacist_qualification !== undefined ? data.pharmacist_qualification || null : existing.pharmacist_qualification || null,
    pharmacist_reg_no: data.pharmacist_reg_no !== undefined ? data.pharmacist_reg_no || null : existing.pharmacist_reg_no || null,
    pharmacist_authority: data.pharmacist_authority !== undefined ? data.pharmacist_authority || null : existing.pharmacist_authority || null,
    pharmacist_status: data.pharmacist_status !== undefined ? data.pharmacist_status || 'Currently Appointed' : existing.pharmacist_status || 'Currently Appointed',
    license_doc_id: data.license_doc_id ?? existing.license_doc_id,
    shop_photo_doc_id: data.shop_photo_doc_id ?? existing.shop_photo_doc_id,
    pharmacist_photo_doc_id: data.pharmacist_photo_doc_id ?? existing.pharmacist_photo_doc_id,
    whatsapp_number: data.whatsapp_number !== undefined ? data.whatsapp_number || null : existing.whatsapp_number,
    whatsapp_message: data.whatsapp_message !== undefined ? data.whatsapp_message || null : existing.whatsapp_message,
    storefront_template: safeTemplate ?? existing.storefront_template ?? 'classic_blue',
    app_notifications_enabled:
      data.app_notifications_enabled !== undefined
        ? Boolean(data.app_notifications_enabled)
        : existing.app_notifications_enabled,
    whatsapp_notifications_enabled:
      data.whatsapp_notifications_enabled !== undefined
        ? Boolean(data.whatsapp_notifications_enabled)
        : existing.whatsapp_notifications_enabled,
  };
  // Pharmacist photo is COMPULSORY; License & Registration docs are optional.
  const ready =
    Boolean(merged.email && String(merged.email).trim()) &&
    Boolean(merged.license_no && String(merged.license_no).trim()) &&
    Boolean(merged.shop_registration_no && String(merged.shop_registration_no).trim()) &&
    Boolean(merged.pharmacist_photo_doc_id);
  const nextSubdomainStatus =
    ready && existing.subdomain_status === 'PENDING' ? 'READY' : existing.subdomain_status;

  const res = await query(
    `UPDATE pharmacies
        SET email = $1,
            address = $2,
            pincode = $3,
            shop_registration_no = $4,
            license_no = $5,
            license_doc_id = $6,
            shop_photo_doc_id = $7,
            pharmacist_photo_doc_id = $8,
            whatsapp_number = $9,
            whatsapp_message = $10,
            storefront_template = $11,
            app_notifications_enabled = $12,
            whatsapp_notifications_enabled = $13,
            profile_completed = $14,
            profile_completed_at = CASE WHEN $14 = TRUE AND profile_completed_at IS NULL THEN NOW() ELSE profile_completed_at END,
            subdomain_status = $15,
            license_holder_name = $17,
            license_type = $18,
            issuing_authority = $19,
            license_issue_date = $20,
            license_valid_until = $21,
            pharmacist_name = $22,
            pharmacist_qualification = $23,
            pharmacist_reg_no = $24,
            pharmacist_authority = $25,
            pharmacist_status = $26,
            updated_at = NOW()
      WHERE id = $16
      RETURNING *`,
    [
      merged.email,
      merged.address,
      merged.pincode,
      merged.shop_registration_no,
      merged.license_no,
      merged.license_doc_id,
      merged.shop_photo_doc_id,
      merged.pharmacist_photo_doc_id,
      merged.whatsapp_number,
      merged.whatsapp_message,
      merged.storefront_template,
      merged.app_notifications_enabled,
      merged.whatsapp_notifications_enabled,
      ready,
      nextSubdomainStatus,
      pharmacyId,
      merged.license_holder_name,
      merged.license_type,
      merged.issuing_authority,
      merged.license_issue_date,
      merged.license_valid_until,
      merged.pharmacist_name,
      merged.pharmacist_qualification,
      merged.pharmacist_reg_no,
      merged.pharmacist_authority,
      merged.pharmacist_status,
    ]
  );

  if (merged.email) {
    await query(
      `UPDATE users SET email = $1, updated_at = NOW() WHERE pharmacy_id = $2 AND role = 'owner'`,
      [String(merged.email).toLowerCase(), pharmacyId]
    );
  }
  return res.rows[0];
}

async function setSubdomainStatus(pharmacyId, status, adminId) {
  if (useMock()) {
    const p = getMock().state.pharmacies.find((x) => x.id === pharmacyId);
    if (!p) return null;
    p.subdomain_status = status;
    if (status === 'ACTIVE') {
      p.subdomain_released_at = new Date().toISOString();
      p.subdomain_released_by = adminId;
    }
    p.updated_at = new Date().toISOString();
    return p;
  }
  const res = await query(
    `UPDATE pharmacies
        SET subdomain_status = $1,
            subdomain_released_at = CASE WHEN $1 = 'ACTIVE' THEN NOW() ELSE subdomain_released_at END,
            subdomain_released_by = CASE WHEN $1 = 'ACTIVE' THEN $2 ELSE subdomain_released_by END,
            updated_at = NOW()
      WHERE id = $3
      RETURNING *`,
    [status, adminId, pharmacyId]
  );
  return res.rows[0] || null;
}

// ============================================================================
// DOCUMENT RECORDS (METADATA POINTER ONLY — CIPHERTEXT IN FIRESTORE)
// ============================================================================
async function saveDocumentRecord(record) {
  if (useMock()) {
    const entry = { ...record, created_at: new Date().toISOString() };
    getMock().state.document_records.unshift(entry);
    return entry;
  }
  const res = await query(
    `INSERT INTO document_records
       (id, pharmacy_id, doc_category, storage_backend, encrypted_format, chunk_count, plain_size_bytes, encrypted_size_bytes, uploaded_by)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
     RETURNING *`,
    [
      record.id,
      record.pharmacyId,
      record.docCategory,
      record.storageBackend,
      record.encryptedFormat,
      record.chunkCount,
      record.plainSizeBytes,
      record.encryptedSizeBytes,
      record.uploadedBy,
    ]
  );
  return res.rows[0];
}

async function getDocumentRecord(docId) {
  if (useMock()) {
    return getMock().state.document_records.find((d) => d.id === docId) || null;
  }
  const res = await query('SELECT * FROM document_records WHERE id = $1 LIMIT 1', [docId]);
  return res.rows[0] || null;
}

async function listPharmacyDocuments(pharmacyId) {
  if (useMock()) {
    return getMock().state.document_records.filter((d) => d.pharmacy_id === pharmacyId);
  }
  const res = await query(
    'SELECT * FROM document_records WHERE pharmacy_id = $1 ORDER BY created_at DESC',
    [pharmacyId]
  );
  return res.rows;
}

// ============================================================================
// WEEKLY MEDICINE UPDATE HISTORY
// ============================================================================
async function recordWeeklyMedicineUpdate({
  pharmacyId,
  actorId,
  addedDelta = 0,
  modifiedDelta = 0,
  summary = 'Medicine inventory updated',
}) {
  const week = getISOWeekInfo(new Date());
  if (useMock()) {
    const { state, uuid } = getMock();
    let row = state.medicine_update_history.find(
      (h) => h.pharmacy_id === pharmacyId && h.iso_year === week.isoYear && h.iso_week === week.isoWeek
    );
    if (row) {
      row.update_count += 1;
      row.medicines_added += addedDelta;
      row.medicines_modified += modifiedDelta;
      row.last_summary = summary;
      row.last_updated_by = actorId;
      row.last_updated_at = new Date().toISOString();
    } else {
      row = {
        id: uuid(),
        pharmacy_id: pharmacyId,
        iso_year: week.isoYear,
        iso_week: week.isoWeek,
        week_start: week.weekStart,
        week_end: week.weekEnd,
        update_count: 1,
        medicines_added: addedDelta,
        medicines_modified: modifiedDelta,
        last_summary: summary,
        last_updated_by: actorId,
        last_updated_at: new Date().toISOString(),
      };
      state.medicine_update_history.unshift(row);
    }
    return row;
  }

  const res = await query(
    `INSERT INTO medicine_update_history
       (pharmacy_id, iso_year, iso_week, week_start, week_end, update_count, medicines_added, medicines_modified, last_summary, last_updated_by, last_updated_at)
     VALUES ($1,$2,$3,$4,$5,1,$6,$7,$8,$9,NOW())
     ON CONFLICT (pharmacy_id, iso_year, iso_week)
     DO UPDATE SET
       update_count = medicine_update_history.update_count + 1,
       medicines_added = medicine_update_history.medicines_added + EXCLUDED.medicines_added,
       medicines_modified = medicine_update_history.medicines_modified + EXCLUDED.medicines_modified,
       last_summary = EXCLUDED.last_summary,
       last_updated_by = EXCLUDED.last_updated_by,
       last_updated_at = NOW()
     RETURNING *`,
    [pharmacyId, week.isoYear, week.isoWeek, week.weekStart, week.weekEnd, addedDelta, modifiedDelta, summary, actorId]
  );
  return res.rows[0];
}

async function getMonthlyComplianceMatrix(yearMonth) {
  const weeks = getWeeksInMonth(yearMonth);
  const pharmacies = await listPharmacies();

  let historyRows;
  if (useMock()) {
    historyRows = getMock().state.medicine_update_history;
  } else {
    const years = [...new Set(weeks.map((w) => w.isoYear))];
    const res = await query(
      `SELECT * FROM medicine_update_history WHERE iso_year = ANY($1::int[])`,
      [years]
    );
    historyRows = res.rows;
  }

  const index = new Map();
  for (const h of historyRows) {
    index.set(`${h.pharmacy_id}:${h.iso_year}:${h.iso_week}`, h);
  }

  const currentWeek = getISOWeekInfo(new Date());
  const matrix = pharmacies.map((p) => {
    const weekStatuses = weeks.map((w) => {
      const hit = index.get(`${p.id}:${w.isoYear}:${w.isoWeek}`);
      return {
        key: w.key,
        isoYear: w.isoYear,
        isoWeek: w.isoWeek,
        weekStart: w.weekStart,
        weekEnd: w.weekEnd,
        updated: Boolean(hit),
        updateCount: hit?.update_count || 0,
        lastUpdatedAt: hit?.last_updated_at || null,
        lastSummary: hit?.last_summary || null,
      };
    });
    const missedWeeks = weekStatuses.filter((s) => !s.updated).length;
    const thisWeekHit = index.get(`${p.id}:${currentWeek.isoYear}:${currentWeek.isoWeek}`);
    const latestUpdate = weekStatuses
      .filter((s) => s.lastUpdatedAt)
      .sort((a, b) => new Date(b.lastUpdatedAt).getTime() - new Date(a.lastUpdatedAt).getTime())[0];

    return {
      pharmacyId: p.id,
      pharmacyName: p.name,
      slug: p.slug,
      city: p.city,
      state: p.state,
      ownerName: p.owner_name,
      contactNo: p.contact_no,
      medicineCount: Number(p.medicine_count || 0),
      updatedThisWeek: Boolean(thisWeekHit),
      lastUpdatedAt: thisWeekHit?.last_updated_at || latestUpdate?.lastUpdatedAt || null,
      weekStatuses,
      missedWeeks,
      compliant: missedWeeks === 0,
    };
  });

  const updatedThisWeekCount = matrix.filter((m) => m.updatedThisWeek).length;
  const missedThisWeekCount = matrix.length - updatedThisWeekCount;
  const totalMedicinesSynced = matrix.reduce((sum, m) => sum + Number(m.medicineCount || 0), 0);
  const complianceRate = matrix.length
    ? Math.round((updatedThisWeekCount / matrix.length) * 100)
    : 100;

  return {
    month: yearMonth,
    weeks,
    summary: {
      totalPharmacies: matrix.length,
      updatedThisWeek: updatedThisWeekCount,
      missedThisWeek: missedThisWeekCount,
      totalMedicinesSynced,
      complianceRate,
    },
    pharmacies: matrix,
  };
}

async function getPharmacyWeeklyHistory(pharmacyId, limit = 16) {
  if (useMock()) {
    return getMock()
      .state.medicine_update_history.filter((h) => h.pharmacy_id === pharmacyId)
      .sort((a, b) => (b.iso_year * 100 + b.iso_week) - (a.iso_year * 100 + a.iso_week))
      .slice(0, limit);
  }
  const res = await query(
    `SELECT * FROM medicine_update_history
      WHERE pharmacy_id = $1
      ORDER BY iso_year DESC, iso_week DESC
      LIMIT $2`,
    [pharmacyId, limit]
  );
  return res.rows;
}

// ============================================================================
// MEDICINES
// ============================================================================
async function listMedicines(pharmacyId, { search = '', lowStockOnly = false, publicOnly = false } = {}) {
  const q = String(search || '').trim().toLowerCase();
  if (useMock()) {
    return getMock()
      .state.medicines.filter((m) => {
        if (m.pharmacy_id !== pharmacyId || !m.is_active) return false;
        if (lowStockOnly && Number(m.quantity) > Number(m.low_stock_threshold)) return false;
        if (q) {
          const hit =
            (m.name || '').toLowerCase().includes(q) ||
            (m.brand_name || '').toLowerCase().includes(q) ||
            (m.generic_name || '').toLowerCase().includes(q) ||
            (m.category || '').toLowerCase().includes(q);
          if (!hit) return false;
        }
        return true;
      })
      .map((m) =>
        publicOnly
          ? {
              id: m.id,
              name: m.name,
              generic_name: m.generic_name,
              brand_name: m.brand_name,
              category: m.category,
              manufacturer: m.manufacturer,
              quantity: m.quantity,
              unit: m.unit,
              low_stock_threshold: m.low_stock_threshold ?? 10,
              mrp: m.mrp,
              purchase_price:
                m.purchase_price !== null && m.purchase_price !== undefined && Number(m.purchase_price) > 0
                  ? Number(m.purchase_price)
                  : null,
              expiry_date: m.expiry_date,
              prescription_required: m.prescription_required,
              in_stock: Number(m.quantity) > 0,
              updated_at: m.updated_at,
            }
          : m
      );
  }

  const clauses = ['pharmacy_id = $1', 'is_active = TRUE'];
  const params = [pharmacyId];
  if (lowStockOnly) clauses.push('quantity <= low_stock_threshold');
  if (q) {
    params.push(`%${q}%`);
    clauses.push(`(name ILIKE $${params.length} OR brand_name ILIKE $${params.length} OR generic_name ILIKE $${params.length} OR category ILIKE $${params.length})`);
  }

  const cols = publicOnly
    ? 'id, name, generic_name, brand_name, category, manufacturer, quantity, unit, low_stock_threshold, mrp, purchase_price, expiry_date, prescription_required, (quantity > 0) AS in_stock, updated_at'
    : '*';

  const res = await query(
    `SELECT ${cols} FROM medicines WHERE ${clauses.join(' AND ')} ORDER BY name ASC`,
    params
  );
  return res.rows;
}

async function createMedicine(pharmacyId, data, actorId) {
  if (useMock()) {
    const { state, uuid } = getMock();
    const med = {
      id: uuid(),
      pharmacy_id: pharmacyId,
      name: data.name,
      generic_name: data.generic_name || null,
      brand_name: data.brand_name || null,
      category: data.category || 'General',
      batch_no: data.batch_no || null,
      manufacturer: data.manufacturer || null,
      quantity: Number(data.quantity || 0),
      unit: data.unit || 'Strip',
      low_stock_threshold: Number(data.low_stock_threshold ?? 10),
      purchase_price:
        data.purchase_price === null || data.purchase_price === undefined || data.purchase_price === ''
          ? null
          : Number(data.purchase_price),
      mrp: Number(data.mrp || 0),
      selling_price: Number(data.selling_price || data.mrp || 0),
      gst_percent: Number(data.gst_percent || 0),
      expiry_date: data.expiry_date || null,
      rack_location: data.rack_location || null,
      prescription_required: Boolean(data.prescription_required),
      is_active: true,
      last_updated_by: actorId,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.medicines.unshift(med);
    await recordWeeklyMedicineUpdate({
      pharmacyId,
      actorId,
      addedDelta: 1,
      summary: `Added medicine: ${med.name} (Qty: ${med.quantity})`,
    });
    return med;
  }

  const res = await query(
    `INSERT INTO medicines
       (pharmacy_id, name, generic_name, brand_name, category, batch_no, manufacturer,
        quantity, unit, low_stock_threshold, purchase_price, mrp, selling_price,
        gst_percent, expiry_date, rack_location, prescription_required, last_updated_by)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18)
     RETURNING *`,
    [
      pharmacyId,
      data.name,
      data.generic_name || null,
      data.brand_name || null,
      data.category || 'General',
      data.batch_no || null,
      data.manufacturer || null,
      Number(data.quantity || 0),
      data.unit || 'Strip',
      Number(data.low_stock_threshold ?? 10),
      data.purchase_price === null || data.purchase_price === undefined || data.purchase_price === ''
        ? null
        : Number(data.purchase_price),
      Number(data.mrp || 0),
      Number(data.selling_price || data.mrp || 0),
      Number(data.gst_percent || 0),
      data.expiry_date || null,
      data.rack_location || null,
      Boolean(data.prescription_required),
      actorId,
    ]
  );
  const med = res.rows[0];
  await recordWeeklyMedicineUpdate({
    pharmacyId,
    actorId,
    addedDelta: 1,
    summary: `Added medicine: ${med.name} (Qty: ${med.quantity})`,
  });
  return med;
}

async function updateMedicine(pharmacyId, medId, data, actorId) {
  if (useMock()) {
    const med = getMock().state.medicines.find(
      (m) => m.id === medId && m.pharmacy_id === pharmacyId && m.is_active
    );
    if (!med) return null;
    Object.assign(med, {
      ...data,
      quantity: data.quantity !== undefined ? Number(data.quantity) : med.quantity,
      mrp: data.mrp !== undefined ? Number(data.mrp) : med.mrp,
      selling_price: data.selling_price !== undefined ? Number(data.selling_price) : med.selling_price,
      purchase_price:
        data.purchase_price !== undefined
          ? (data.purchase_price === null || data.purchase_price === ''
              ? null
              : Number(data.purchase_price))
          : med.purchase_price,
      gst_percent: data.gst_percent !== undefined ? Number(data.gst_percent) : med.gst_percent,
      low_stock_threshold:
        data.low_stock_threshold !== undefined
          ? Number(data.low_stock_threshold)
          : med.low_stock_threshold,
      last_updated_by: actorId,
      updated_at: new Date().toISOString(),
    });
    await recordWeeklyMedicineUpdate({
      pharmacyId,
      actorId,
      modifiedDelta: 1,
      summary: `Updated medicine: ${med.name} (Qty: ${med.quantity})`,
    });
    return med;
  }

  const allowed = [
    'name', 'generic_name', 'brand_name', 'category', 'batch_no', 'manufacturer',
    'quantity', 'unit', 'low_stock_threshold', 'purchase_price', 'mrp', 'selling_price',
    'gst_percent', 'expiry_date', 'rack_location', 'prescription_required',
  ];
  const sets = [];
  const params = [];
  for (const key of allowed) {
    if (data[key] !== undefined) {
      params.push(data[key]);
      sets.push(`${key} = $${params.length}`);
    }
  }
  if (!sets.length) return null;
  params.push(actorId, medId, pharmacyId);
  const res = await query(
    `UPDATE medicines
        SET ${sets.join(', ')}, last_updated_by = $${params.length - 2}, updated_at = NOW()
      WHERE id = $${params.length - 1} AND pharmacy_id = $${params.length} AND is_active = TRUE
      RETURNING *`,
    params
  );
  if (res.rowCount === 0) return null;
  const med = res.rows[0];
  await recordWeeklyMedicineUpdate({
    pharmacyId,
    actorId,
    modifiedDelta: 1,
    summary: `Updated medicine: ${med.name} (Qty: ${med.quantity})`,
  });
  return med;
}

async function deleteMedicine(pharmacyId, medId, actorId) {
  if (useMock()) {
    const med = getMock().state.medicines.find(
      (m) => m.id === medId && m.pharmacy_id === pharmacyId && m.is_active
    );
    if (!med) return null;
    med.is_active = false;
    med.updated_at = new Date().toISOString();
    await recordWeeklyMedicineUpdate({
      pharmacyId,
      actorId,
      modifiedDelta: 1,
      summary: `Removed medicine: ${med.name}`,
    });
    return med;
  }
  const res = await query(
    `UPDATE medicines SET is_active = FALSE, updated_at = NOW()
      WHERE id = $1 AND pharmacy_id = $2 AND is_active = TRUE
      RETURNING *`,
    [medId, pharmacyId]
  );
  if (res.rowCount === 0) return null;
  await recordWeeklyMedicineUpdate({
    pharmacyId,
    actorId,
    modifiedDelta: 1,
    summary: `Removed medicine: ${res.rows[0].name}`,
  });
  return res.rows[0];
}

// ============================================================================
// DAILY BILLING
// ============================================================================
async function listBills(pharmacyId, { date = null, limit = 100 } = {}) {
  if (useMock()) {
    return getMock()
      .state.bills.filter((b) => b.pharmacy_id === pharmacyId && (!date || b.bill_date === date))
      .sort((a, b) => new Date(b.created_at) - new Date(a.created_at))
      .slice(0, limit);
  }
  const params = [pharmacyId];
  let where = 'WHERE b.pharmacy_id = $1';
  if (date) {
    params.push(date);
    where += ` AND b.bill_date = $${params.length}`;
  }
  params.push(limit);
  const res = await query(
    `SELECT b.*,
            COALESCE(json_agg(bi.*) FILTER (WHERE bi.id IS NOT NULL), '[]'::json) AS items
       FROM bills b
       LEFT JOIN bill_items bi ON bi.bill_id = b.id
       ${where}
       GROUP BY b.id
       ORDER BY b.created_at DESC
       LIMIT $${params.length}`,
    params
  );
  return res.rows;
}

async function createBill(pharmacyId, data, actorId) {
  const items = Array.isArray(data.items) ? data.items : [];
  let subtotal = 0;
  let gstAmount = 0;
  const computedItems = items.map((it) => {
    const qty = Number(it.quantity);
    const price = Number(it.unit_price);
    const gstPct = Number(it.gst_percent || 0);
    const base = qty * price;
    const tax = (base * gstPct) / 100;
    subtotal += base;
    gstAmount += tax;
    return {
      medicine_id: it.medicine_id || null,
      medicine_name: it.medicine_name,
      batch_no: it.batch_no || null,
      quantity: qty,
      unit_price: price,
      gst_percent: gstPct,
      line_total: Number((base + tax).toFixed(2)),
    };
  });
  const discount = Number(data.discount_amount || 0);
  const total = Math.max(0, subtotal + gstAmount - discount);
  const billDate = data.bill_date || new Date().toISOString().slice(0, 10);

  if (useMock()) {
    const { state, uuid } = getMock();
    const seq = state.bills.filter((b) => b.pharmacy_id === pharmacyId).length + 1;
    const invoiceNo = `INV-${billDate.slice(0, 4)}-${String(seq).padStart(4, '0')}`;
    const bill = {
      id: uuid(),
      pharmacy_id: pharmacyId,
      invoice_no: invoiceNo,
      bill_date: billDate,
      customer_name: data.customer_name || 'Walk-in Customer',
      customer_phone: data.customer_phone || null,
      doctor_name: data.doctor_name || null,
      payment_method: data.payment_method || 'CASH',
      subtotal: Number(subtotal.toFixed(2)),
      discount_amount: Number(discount.toFixed(2)),
      gst_amount: Number(gstAmount.toFixed(2)),
      total_amount: Number(total.toFixed(2)),
      notes: data.notes || null,
      created_by: actorId,
      created_at: new Date().toISOString(),
      items: computedItems.map((it) => ({ id: uuid(), ...it })),
    };

    // Deduct stock if linked medicine_id
    for (const it of computedItems) {
      if (it.medicine_id) {
        const med = state.medicines.find((m) => m.id === it.medicine_id && m.pharmacy_id === pharmacyId);
        if (med) {
          med.quantity = Math.max(0, Number(med.quantity) - it.quantity);
          med.updated_at = new Date().toISOString();
        }
      }
    }
    state.bills.unshift(bill);
    await recordWeeklyMedicineUpdate({
      pharmacyId,
      actorId,
      modifiedDelta: computedItems.length,
      summary: `Created bill ${invoiceNo} (₹${bill.total_amount})`,
    });
    return bill;
  }

  return withTransaction(async (client) => {
    const countRes = await client.query('SELECT COUNT(*)::int AS c FROM bills WHERE pharmacy_id = $1', [pharmacyId]);
    const invoiceNo = `INV-${billDate.slice(0, 4)}-${String(countRes.rows[0].c + 1).padStart(4, '0')}`;

    const billRes = await client.query(
      `INSERT INTO bills
         (pharmacy_id, invoice_no, bill_date, customer_name, customer_phone, doctor_name,
          payment_method, subtotal, discount_amount, gst_amount, total_amount, notes, created_by)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)
       RETURNING *`,
      [
        pharmacyId,
        invoiceNo,
        billDate,
        data.customer_name || 'Walk-in Customer',
        data.customer_phone || null,
        data.doctor_name || null,
        data.payment_method || 'CASH',
        Number(subtotal.toFixed(2)),
        Number(discount.toFixed(2)),
        Number(gstAmount.toFixed(2)),
        Number(total.toFixed(2)),
        data.notes || null,
        actorId,
      ]
    );
    const bill = billRes.rows[0];
    bill.items = [];

    for (const it of computedItems) {
      const itemRes = await client.query(
        `INSERT INTO bill_items (bill_id, medicine_id, medicine_name, batch_no, quantity, unit_price, gst_percent, line_total)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
         RETURNING *`,
        [bill.id, it.medicine_id, it.medicine_name, it.batch_no, it.quantity, it.unit_price, it.gst_percent, it.line_total]
      );
      bill.items.push(itemRes.rows[0]);
      if (it.medicine_id) {
        await client.query(
          `UPDATE medicines SET quantity = GREATEST(0, quantity - $1), updated_at = NOW()
            WHERE id = $2 AND pharmacy_id = $3`,
          [it.quantity, it.medicine_id, pharmacyId]
        );
      }
    }
    return bill;
  });
}

// ============================================================================
// INQUIRIES & SUBSCRIPTIONS
// ============================================================================
async function listInquiries() {
  if (useMock()) return getMock().state.inquiries;
  const res = await query('SELECT * FROM inquiries ORDER BY created_at DESC');
  return res.rows;
}

async function createInquiry(data) {
  if (useMock()) {
    const { state, uuid } = getMock();
    const row = {
      id: uuid(),
      pharmacy_name: data.pharmacy_name,
      owner_name: data.owner_name,
      contact_no: data.contact_no,
      email: data.email || null,
      city: data.city,
      state: data.state,
      plan_name: data.plan_name || null,
      billing_cycle: data.billing_cycle || null,
      plan_price: data.plan_price || null,
      message: data.message || null,
      status: 'NEW',
      admin_notes: null,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.inquiries.unshift(row);
    return row;
  }
  const res = await query(
    `INSERT INTO inquiries (pharmacy_name, owner_name, contact_no, email, city, state, plan_name, billing_cycle, plan_price, message)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)
     RETURNING *`,
    [
      data.pharmacy_name,
      data.owner_name,
      data.contact_no,
      data.email || null,
      data.city,
      data.state,
      data.plan_name || null,
      data.billing_cycle || null,
      data.plan_price || null,
      data.message || null,
    ]
  );
  return res.rows[0];
}

async function updateInquiry(id, { status, admin_notes }) {
  if (useMock()) {
    const row = getMock().state.inquiries.find((i) => i.id === id);
    if (!row) return null;
    if (status) row.status = status;
    if (admin_notes !== undefined) row.admin_notes = admin_notes;
    row.updated_at = new Date().toISOString();
    return row;
  }
  const res = await query(
    `UPDATE inquiries
        SET status = COALESCE($1, status),
            admin_notes = COALESCE($2, admin_notes),
            updated_at = NOW()
      WHERE id = $3
      RETURNING *`,
    [status || null, admin_notes ?? null, id]
  );
  return res.rows[0] || null;
}

async function listSubscriptions(pharmacyId = null) {
  if (useMock()) {
    const { state } = getMock();
    return state.subscriptions
      .filter((s) => !pharmacyId || s.pharmacy_id === pharmacyId)
      .map((s) => ({
        ...s,
        pharmacy_name: state.pharmacies.find((p) => p.id === s.pharmacy_id)?.name || s.pharmacy_name,
      }));
  }
  const params = [];
  let where = '';
  if (pharmacyId) {
    params.push(pharmacyId);
    where = 'WHERE s.pharmacy_id = $1';
  }
  const res = await query(
    `SELECT s.*, p.name AS pharmacy_name, p.slug AS pharmacy_slug
       FROM subscriptions s
       JOIN pharmacies p ON p.id = s.pharmacy_id
       ${where}
       ORDER BY s.billing_month DESC, s.created_at DESC`,
    params
  );
  return res.rows;
}

async function createSubscription(data, adminId) {
  if (useMock()) {
    const { state, uuid } = getMock();
    const pharma = state.pharmacies.find((p) => p.id === data.pharmacy_id);
    if (!pharma) return null;
    const row = {
      id: uuid(),
      pharmacy_id: data.pharmacy_id,
      pharmacy_name: pharma.name,
      plan_name: data.plan_name || 'Standard Monthly',
      billing_month: data.billing_month,
      amount: Number(data.amount),
      currency: data.currency || 'INR',
      status: data.status || 'PAID',
      payment_mode: data.payment_mode || 'UPI',
      reference_no: data.reference_no || null,
      paid_at: data.status === 'PAID' ? new Date().toISOString() : null,
      notes: data.notes || null,
      recorded_by: adminId,
      created_at: new Date().toISOString(),
    };
    state.subscriptions.unshift(row);
    return row;
  }
  const res = await query(
    `INSERT INTO subscriptions
       (pharmacy_id, plan_name, billing_month, amount, currency, status, payment_mode, reference_no, paid_at, notes, recorded_by)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8, CASE WHEN $6 = 'PAID' THEN NOW() ELSE NULL END, $9, $10)
     RETURNING *`,
    [
      data.pharmacy_id,
      data.plan_name || 'Standard Monthly',
      data.billing_month,
      Number(data.amount),
      data.currency || 'INR',
      data.status || 'PAID',
      data.payment_mode || 'UPI',
      data.reference_no || null,
      data.notes || null,
      adminId,
    ]
  );
  return res.rows[0];
}

// ============================================================================
// CHAT MESSAGES (Auto-deletes messages older than 7 days)
// ============================================================================
async function purgeOldChatMessages(days = 7) {
  const safeDays = Math.max(1, Number(days) || 7);
  if (useMock()) {
    const { state } = getMock();
    const cutoffMs = Date.now() - safeDays * 86400000;
    const before = state.chat_messages.length;
    state.chat_messages = state.chat_messages.filter(
      (m) => new Date(m.created_at).getTime() >= cutoffMs
    );
    return before - state.chat_messages.length;
  }
  const res = await query(
    `DELETE FROM chat_messages WHERE created_at < NOW() - ($1::int || ' days')::interval`,
    [safeDays]
  );
  return res.rowCount || 0;
}

async function listChatConversations() {
  await purgeOldChatMessages(7);
  const pharmacies = await listPharmacies();
  if (useMock()) {
    const { state } = getMock();
    return pharmacies.map((p) => {
      const msgs = state.chat_messages.filter((m) => m.pharmacy_id === p.id);
      const last = msgs[msgs.length - 1] || null;
      const unreadForAdmin = msgs.filter((m) => m.sender_role === 'owner' && !m.is_read).length;
      return {
        pharmacyId: p.id,
        pharmacyName: p.name,
        ownerName: p.owner_name,
        city: p.city,
        lastMessage: last?.message || null,
        lastMessageAt: last?.created_at || null,
        unreadCount: unreadForAdmin,
      };
    });
  }
  const res = await query(
    `SELECT p.id AS "pharmacyId", p.name AS "pharmacyName", p.owner_name AS "ownerName", p.city,
            last_msg.message AS "lastMessage", last_msg.created_at AS "lastMessageAt",
            COALESCE(unread.cnt, 0)::int AS "unreadCount"
       FROM pharmacies p
       LEFT JOIN LATERAL (
         SELECT message, created_at FROM chat_messages
          WHERE pharmacy_id = p.id ORDER BY created_at DESC LIMIT 1
       ) last_msg ON TRUE
       LEFT JOIN LATERAL (
         SELECT COUNT(*) AS cnt FROM chat_messages
          WHERE pharmacy_id = p.id AND sender_role = 'owner' AND is_read = FALSE
       ) unread ON TRUE
       ORDER BY last_msg.created_at DESC NULLS LAST, p.name ASC`
  );
  return res.rows;
}

async function listChatMessages(pharmacyId, limit = 200) {
  await purgeOldChatMessages(7);
  if (useMock()) {
    return getMock()
      .state.chat_messages.filter((m) => m.pharmacy_id === pharmacyId)
      .slice(-limit);
  }
  const res = await query(
    `SELECT * FROM chat_messages WHERE pharmacy_id = $1 ORDER BY created_at ASC LIMIT $2`,
    [pharmacyId, limit]
  );
  return res.rows;
}

async function saveChatMessage({ pharmacyId, senderId, senderRole, senderName, message }) {
  if (useMock()) {
    const { state, uuid } = getMock();
    const row = {
      id: uuid(),
      pharmacy_id: pharmacyId,
      sender_id: senderId,
      sender_role: senderRole,
      sender_name: senderName,
      message,
      is_read: false,
      created_at: new Date().toISOString(),
    };
    state.chat_messages.push(row);
    return row;
  }
  const res = await query(
    `INSERT INTO chat_messages (pharmacy_id, sender_id, sender_role, sender_name, message)
     VALUES ($1,$2,$3,$4,$5)
     RETURNING *`,
    [pharmacyId, senderId, senderRole, senderName, message]
  );
  return res.rows[0];
}

async function markChatRead(pharmacyId, readerRole) {
  const senderToMark = readerRole === 'super_admin' ? 'owner' : 'super_admin';
  if (useMock()) {
    for (const m of getMock().state.chat_messages) {
      if (m.pharmacy_id === pharmacyId && m.sender_role === senderToMark) {
        m.is_read = true;
      }
    }
    return;
  }
  await query(
    `UPDATE chat_messages SET is_read = TRUE WHERE pharmacy_id = $1 AND sender_role = $2 AND is_read = FALSE`,
    [pharmacyId, senderToMark]
  );
}

// ============================================================================
// DASHBOARD SUMMARIES
// ============================================================================
function classifyMedicineType(m) {
  const haystack = `${m.unit || ''} ${m.category || ''} ${m.name || ''} ${m.brand_name || ''}`.toLowerCase();
  if (haystack.includes('cap') || haystack.includes('softgel')) return 'Capsules';
  if (haystack.includes('syrup') || haystack.includes('susp') || haystack.includes('liquid') || haystack.includes('bottle') || haystack.includes('ml')) return 'Syrups';
  if (haystack.includes('inj') || haystack.includes('vial') || haystack.includes('ampoule')) return 'Injections';
  if (haystack.includes('tab') || haystack.includes('strip') || haystack.includes('pill')) return 'Tablets';
  if (haystack.includes('sachet') || haystack.includes('powder') || haystack.includes('cream') || haystack.includes('drop') || haystack.includes('gel') || haystack.includes('oint')) return 'Other';
  return 'Other';
}

function getLastNMonths(n = 6) {
  const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const now = new Date();
  const out = [];
  for (let i = n - 1; i >= 0; i--) {
    const d = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - i, 1));
    const ym = `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`;
    out.push({ month: ym, label: names[d.getUTCMonth()] });
  }
  return out;
}

async function listAllActiveMedicinesWithPharmacy() {
  if (useMock()) {
    const { state } = getMock();
    return state.medicines
      .filter((m) => m.is_active)
      .map((m) => {
        const p = state.pharmacies.find((x) => x.id === m.pharmacy_id);
        return {
          ...m,
          pharmacy_name: p?.name || 'Pharmacy',
          pharmacy_city: p?.city || '',
          pharmacy_state: p?.state || '',
        };
      });
  }
  const res = await query(
    `SELECT m.*, p.name AS pharmacy_name, p.city AS pharmacy_city, p.state AS pharmacy_state
       FROM medicines m
       JOIN pharmacies p ON p.id = m.pharmacy_id
      WHERE m.is_active = TRUE
      ORDER BY m.expiry_date ASC NULLS LAST, m.name ASC`
  );
  return res.rows;
}

async function getSuperAdminDashboard(monthsWindow = 6) {
  const pharmacies = await listPharmacies();
  const users = await listAllUsers();
  const inquiries = await listInquiries();
  const subscriptions = await listSubscriptions();
  const allMeds = await listAllActiveMedicinesWithPharmacy();
  const currentMonth = new Date().toISOString().slice(0, 7);
  const today = new Date().toISOString().slice(0, 10);
  const compliance = await getMonthlyComplianceMatrix(currentMonth);

  const totalMedicines = allMeds.length;
  const totalUnitsInStock = allMeds.reduce((s, m) => s + Number(m.quantity || 0), 0);
  const lowStockCount = allMeds.filter(
    (m) => Number(m.quantity || 0) <= Number(m.low_stock_threshold ?? 10)
  ).length;

  const nowMs = Date.now();
  const soonMs = nowMs + 30 * 86400000;
  const expiringSoonCount = allMeds.filter((m) => {
    if (!m.expiry_date) return false;
    const t = new Date(m.expiry_date).getTime();
    return t >= nowMs && t <= soonMs;
  }).length;

  const totalRevenue = subscriptions
    .filter((s) => s.status === 'PAID')
    .reduce((sum, s) => sum + Number(s.amount || 0), 0);

  const revenueThisMonth = subscriptions
    .filter((s) => s.billing_month === currentMonth && s.status === 'PAID')
    .reduce((sum, s) => sum + Number(s.amount || 0), 0);

  const pendingRevenue = subscriptions
    .filter((s) => s.status === 'PENDING' || s.status === 'OVERDUE')
    .reduce((sum, s) => sum + Number(s.amount || 0), 0);

  const todayInquiries = inquiries.filter(
    (i) => String(i.created_at || '').slice(0, 10) === today
  ).length;

  const compliantCount = compliance.pharmacies.filter((c) => c.compliant).length;
  const complianceRate = compliance.pharmacies.length
    ? Math.round((compliantCount / compliance.pharmacies.length) * 100)
    : 100;

  // Monthly subscription revenue chart series
  const months = getLastNMonths(Math.min(Math.max(Number(monthsWindow) || 6, 3), 12));
  const monthlyRevenueSeries = months.map((m) => {
    const monthSubs = subscriptions.filter((s) => s.billing_month === m.month);
    const paidAmount = monthSubs
      .filter((s) => s.status === 'PAID')
      .reduce((sum, s) => sum + Number(s.amount || 0), 0);
    const pendingAmount = monthSubs
      .filter((s) => s.status === 'PENDING' || s.status === 'OVERDUE')
      .reduce((sum, s) => sum + Number(s.amount || 0), 0);
    return {
      month: m.month,
      label: m.label,
      paidAmount,
      pendingAmount,
      count: monthSubs.length,
    };
  });

  // Medicine Distribution by dosage form (Tablets, Capsules, Syrups, Injections, Other)
  const order = ['Tablets', 'Capsules', 'Syrups', 'Injections', 'Other'];
  const bucket = new Map(order.map((k) => [k, { label: k, count: 0, units: 0 }]));
  for (const m of allMeds) {
    const type = classifyMedicineType(m);
    const entry = bucket.get(type);
    entry.count += 1;
    entry.units += Number(m.quantity || 0);
  }
  const medicineDistribution = order.map((k) => {
    const e = bucket.get(k);
    return {
      ...e,
      percent: totalMedicines > 0 ? Math.round((e.count / totalMedicines) * 100) : 0,
    };
  });

  return {
    totalPharmacies: pharmacies.length,
    totalMedicines,
    totalUnitsInStock,
    lowStockCount,
    expiringSoonCount,
    activeSubdomains: pharmacies.filter((p) => p.subdomain_status === 'ACTIVE').length,
    readyForSubdomain: pharmacies.filter((p) => p.subdomain_status === 'READY').length,
    pendingProfiles: pharmacies.filter((p) => !p.profile_completed).length,
    totalUsers: users.length,
    newInquiries: inquiries.filter((i) => i.status === 'NEW').length,
    todayInquiries,
    totalRevenue,
    monthlyRevenue: revenueThisMonth,
    pendingRevenue,
    complianceRate,
    complianceSummary: {
      month: currentMonth,
      compliantCount,
      nonCompliantCount: compliance.pharmacies.length - compliantCount,
    },
    monthlyRevenueSeries,
    medicineDistribution,
    recentPharmacies: pharmacies.slice(0, 10),
    recentAuditLogs: await listAuditLogs({ limit: 15 }),
  };
}

async function getExpiringMedicines(days = 30) {
  const allMeds = await listAllActiveMedicinesWithPharmacy();
  const now = Date.now();
  const mode = String(days).toLowerCase();
  const horizonMs = mode === 'expired' ? now : now + (Number(days) || 30) * 86400000;

  return allMeds
    .filter((m) => {
      if (!m.expiry_date) return false;
      const t = new Date(m.expiry_date).getTime();
      if (mode === 'expired') return t < now;
      return t >= now && t <= horizonMs;
    })
    .map((m) => ({
      ...m,
      medicine_type: classifyMedicineType(m),
      days_to_expiry: Math.ceil((new Date(m.expiry_date).getTime() - now) / 86400000),
    }))
    .sort((a, b) => a.days_to_expiry - b.days_to_expiry);
}

async function getCompletePlatformReport() {
  const pharmacies = await listPharmacies();
  const subscriptions = await listSubscriptions();
  const allMeds = await listAllActiveMedicinesWithPharmacy();
  const dash = await getSuperAdminDashboard(6);

  const subByPharma = new Map();
  for (const s of subscriptions) {
    if (s.status !== 'PAID') continue;
    subByPharma.set(s.pharmacy_id, (subByPharma.get(s.pharmacy_id) || 0) + Number(s.amount || 0));
  }
  const unitsByPharma = new Map();
  for (const m of allMeds) {
    unitsByPharma.set(m.pharmacy_id, (unitsByPharma.get(m.pharmacy_id) || 0) + Number(m.quantity || 0));
  }

  const rows = pharmacies.map((p) => ({
    id: p.id,
    name: p.name,
    slug: p.slug,
    ownerName: p.owner_name,
    contactNo: p.contact_no,
    email: p.email || '',
    city: p.city,
    state: p.state,
    shopRegistrationNo: p.shop_registration_no || '',
    licenseNo: p.license_no || '',
    profileCompleted: Boolean(p.profile_completed),
    subdomainStatus: p.subdomain_status,
    medicineCount: p.medicine_count || 0,
    totalStockUnits: unitsByPharma.get(p.id) || 0,
    totalPaidSubscription: subByPharma.get(p.id) || 0,
    appNotificationsEnabled: Boolean(p.app_notifications_enabled),
    whatsappNotificationsEnabled: Boolean(p.whatsapp_notifications_enabled),
    addedAt: p.created_at,
  }));

  // State-wise breakdown for analytics
  const stateMap = new Map();
  for (const r of rows) {
    const k = r.state || 'Unknown';
    stateMap.set(k, (stateMap.get(k) || 0) + 1);
  }
  const stateBreakdown = Array.from(stateMap.entries())
    .map(([state, count]) => ({ state, count }))
    .sort((a, b) => b.count - a.count);

  return {
    generatedAt: new Date().toISOString(),
    summary: {
      totalPharmacies: dash.totalPharmacies,
      totalMedicines: dash.totalMedicines,
      totalUnitsInStock: dash.totalUnitsInStock,
      totalRevenue: dash.totalRevenue,
      monthlyRevenue: dash.monthlyRevenue,
      pendingRevenue: dash.pendingRevenue,
      activeSubdomains: dash.activeSubdomains,
      complianceRate: dash.complianceRate,
      todayInquiries: dash.todayInquiries,
      expiringSoonCount: dash.expiringSoonCount,
      lowStockCount: dash.lowStockCount,
    },
    monthlyRevenueSeries: dash.monthlyRevenueSeries,
    medicineDistribution: dash.medicineDistribution,
    stateBreakdown,
    pharmacies: rows,
  };
}

async function createDoctor({ doctorName, city, phone, specialization, createdBy = null }) {
  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.doctors) state.doctors = [];
    const entry = {
      id: uuid(),
      doctor_name: doctorName.trim(),
      city: city.trim(),
      phone: phone.trim(),
      specialization: specialization.trim(),
      created_by: createdBy,
      created_at: new Date().toISOString(),
    };
    state.doctors.unshift(entry);
    return {
      id: entry.id,
      doctorName: entry.doctor_name,
      city: entry.city,
      phone: entry.phone,
      specialization: entry.specialization,
      pharmacyName: 'Directory',
      prescriptionBillsCount: 0,
      source: 'MANUAL',
      lastSeenAt: entry.created_at,
    };
  }
  const res = await query(
    `INSERT INTO doctors (doctor_name, city, phone, specialization, created_by)
     VALUES ($1,$2,$3,$4,$5)
     RETURNING id, doctor_name AS "doctorName", city, phone, specialization, created_at AS "lastSeenAt"`,
    [doctorName.trim(), city.trim(), phone.trim(), specialization.trim(), createdBy]
  );
  return { ...res.rows[0], pharmacyName: 'Directory', prescriptionBillsCount: 0, source: 'MANUAL' };
}

async function listDoctorsFromBills() {
  let manualRows = [];
  let billRows = [];
  if (useMock()) {
    const { state } = getMock();
    manualRows = (state.doctors || []).map((d) => ({
      id: d.id,
      doctorName: d.doctor_name,
      city: d.city,
      phone: d.phone,
      specialization: d.specialization,
      pharmacyName: 'Directory',
      prescriptionBillsCount: 0,
      source: 'MANUAL',
      lastSeenAt: d.created_at,
    }));

    const map = new Map();
    for (const b of state.bills) {
      const name = String(b.doctor_name || '').trim();
      if (!name) continue;
      const pharma = state.pharmacies.find((p) => p.id === b.pharmacy_id);
      const key = `${name.toLowerCase()}::${b.pharmacy_id}`;
      const existing = map.get(key) || {
        doctorName: name,
        pharmacyName: pharma?.name || 'Pharmacy',
        city: pharma?.city || '',
        phone: '—',
        specialization: 'Referring Doctor',
        prescriptionBillsCount: 0,
        source: 'BILL',
        lastSeenAt: b.created_at,
      };
      existing.prescriptionBillsCount += 1;
      if (new Date(b.created_at) > new Date(existing.lastSeenAt)) {
        existing.lastSeenAt = b.created_at;
      }
      map.set(key, existing);
    }
    billRows = Array.from(map.values());
  } else {
    const mRes = await query(
      `SELECT id, doctor_name AS "doctorName", city, phone, specialization, created_at AS "lastSeenAt"
         FROM doctors ORDER BY created_at DESC`
    );
    manualRows = mRes.rows.map((d) => ({
      ...d,
      pharmacyName: 'Directory',
      prescriptionBillsCount: 0,
      source: 'MANUAL',
    }));

    const res = await query(
      `SELECT b.doctor_name AS "doctorName",
              p.name AS "pharmacyName",
              p.city,
              COUNT(*)::int AS "prescriptionBillsCount",
              MAX(b.created_at) AS "lastSeenAt"
         FROM bills b
         JOIN pharmacies p ON p.id = b.pharmacy_id
        WHERE b.doctor_name IS NOT NULL AND TRIM(b.doctor_name) <> ''
        GROUP BY b.doctor_name, p.name, p.city
        ORDER BY MAX(b.created_at) DESC`
    );
    billRows = res.rows.map((r) => ({
      ...r,
      phone: '—',
      specialization: 'Referring Doctor',
      source: 'BILL',
    }));
  }

  // Avoid duplicate entries if manually added doctor also appears in bills
  const merged = [...manualRows];
  for (const br of billRows) {
    const match = merged.find(
      (m) => m.doctorName.toLowerCase() === br.doctorName.toLowerCase()
    );
    if (match) {
      match.prescriptionBillsCount += br.prescriptionBillsCount;
      match.pharmacyName = br.pharmacyName;
    } else {
      merged.push(br);
    }
  }
  return merged;
}

// ============================================================================
// NOTIFICATION PERMISSIONS & FCM IN-APP NOTIFICATIONS
// ============================================================================
async function getNotificationPermissions() {
  const pharmacies = await listPharmacies();
  const list = pharmacies.map((p) => ({
    pharmacyId: p.id,
    pharmacyName: p.name,
    ownerName: p.owner_name,
    ownerLoginId: p.owner_login_id || null,
    contactNo: p.contact_no,
    city: p.city,
    state: p.state,
    appNotificationsEnabled: Boolean(p.app_notifications_enabled),
    whatsappNotificationsEnabled: Boolean(p.whatsapp_notifications_enabled),
    updatedAt: p.updated_at,
  }));

  return {
    summary: {
      totalPharmacies: list.length,
      appAllowed: list.filter((x) => x.appNotificationsEnabled).length,
      appDenied: list.filter((x) => !x.appNotificationsEnabled).length,
      whatsappAllowed: list.filter((x) => x.whatsappNotificationsEnabled).length,
      whatsappDenied: list.filter((x) => !x.whatsappNotificationsEnabled).length,
    },
    pharmacies: list,
  };
}

async function saveUserFcmToken(userId, fcmToken) {
  if (useMock()) {
    const u = getMock().state.users.find((x) => x.id === userId);
    if (!u) return null;
    u.fcm_token = fcmToken;
    u.updated_at = new Date().toISOString();
    return sanitizeUser(u);
  }
  const res = await query(
    `UPDATE users SET fcm_token = $1, updated_at = NOW() WHERE id = $2 RETURNING *`,
    [fcmToken, userId]
  );
  return sanitizeUser(res.rows[0]);
}

async function getPharmacyOwnerUser(pharmacyId) {
  if (useMock()) {
    return (
      getMock().state.users.find((u) => u.pharmacy_id === pharmacyId && u.role === 'owner') || null
    );
  }
  const res = await query(
    `SELECT * FROM users WHERE pharmacy_id = $1 AND role = 'owner' ORDER BY created_at ASC LIMIT 1`,
    [pharmacyId]
  );
  return res.rows[0] || null;
}

async function createNotification({
  pharmacyId,
  recipientUserId = null,
  senderId = null,
  senderName = 'Platform Owner',
  title = 'Update Reminder',
  message,
  fcmStatus = 'stored_in_app',
  fcmMessageId = null,
}) {
  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.notifications) state.notifications = [];
    const entry = {
      id: uuid(),
      pharmacy_id: pharmacyId,
      recipient_user_id: recipientUserId,
      sender_id: senderId,
      sender_name: senderName,
      title,
      message,
      delivery_channel: 'fcm_and_inapp',
      fcm_status: fcmStatus,
      fcm_message_id: fcmMessageId,
      is_read: false,
      read_at: null,
      created_at: new Date().toISOString(),
    };
    state.notifications.unshift(entry);
    return entry;
  }
  const res = await query(
    `INSERT INTO notifications
       (pharmacy_id, recipient_user_id, sender_id, sender_name, title, message, delivery_channel, fcm_status, fcm_message_id)
     VALUES ($1,$2,$3,$4,$5,$6,'fcm_and_inapp',$7,$8)
     RETURNING *`,
    [pharmacyId, recipientUserId, senderId, senderName, title, message, fcmStatus, fcmMessageId]
  );
  return res.rows[0];
}

async function listPharmacyNotifications(pharmacyId, limit = 50) {
  if (useMock()) {
    const items = getMock().state.notifications || [];
    return items
      .filter((n) => n.pharmacy_id === pharmacyId)
      .sort((a, b) => new Date(b.created_at) - new Date(a.created_at))
      .slice(0, limit);
  }
  const res = await query(
    `SELECT * FROM notifications WHERE pharmacy_id = $1 ORDER BY created_at DESC LIMIT $2`,
    [pharmacyId, limit]
  );
  return res.rows;
}

async function markNotificationRead(pharmacyId, notifId) {
  if (useMock()) {
    const item = (getMock().state.notifications || []).find(
      (n) => n.id === notifId && n.pharmacy_id === pharmacyId
    );
    if (!item) return null;
    item.is_read = true;
    item.read_at = new Date().toISOString();
    return item;
  }
  const res = await query(
    `UPDATE notifications SET is_read = TRUE, read_at = NOW()
      WHERE id = $1 AND pharmacy_id = $2
      RETURNING *`,
    [notifId, pharmacyId]
  );
  return res.rows[0] || null;
}

async function getPharmacyFullDetails(pharmacyId) {
  const pharmacy = await getPharmacyById(pharmacyId);
  if (!pharmacy) return null;

  const owner = await getPharmacyOwnerUser(pharmacyId);
  const medicines = await listMedicines(pharmacyId);
  const weeklyHistory = await getPharmacyWeeklyHistory(pharmacyId, 24);
  const recentAuditLogs = await listAuditLogs({ pharmacyId, limit: 30 });
  const subscriptions = await listSubscriptions(pharmacyId);
  const notifications = await listPharmacyNotifications(pharmacyId, 20);
  const documents = await listPharmacyDocuments(pharmacyId);

  const nowMs = Date.now();
  const soonMs = nowMs + 30 * 86400000;
  const expiringSoon = medicines.filter((m) => {
    if (!m.expiry_date) return false;
    const t = new Date(m.expiry_date).getTime();
    return t >= nowMs && t <= soonMs;
  }).length;

  return {
    pharmacy: {
      ...pharmacy,
      public_url: `https://${pharmacy.slug}.${env.appDomain}`,
    },
    owner: sanitizeUser(owner),
    medicineStats: {
      totalMedicines: medicines.length,
      totalUnitsInStock: medicines.reduce((s, m) => s + Number(m.quantity || 0), 0),
      lowStockCount: medicines.filter((m) => Number(m.quantity) <= Number(m.low_stock_threshold)).length,
      expiringSoonCount: expiringSoon,
    },
    medicines: medicines.slice(0, 50),
    weeklyHistory,
    recentAuditLogs,
    subscriptions,
    notifications,
    documents,
  };
}

async function getOwnerDashboard(pharmacyId) {
  const pharmacy = await getPharmacyById(pharmacyId);
  const medicines = await listMedicines(pharmacyId);
  const bills = await listBills(pharmacyId);
  const history = await getPharmacyWeeklyHistory(pharmacyId, 4);
  const today = new Date().toISOString().slice(0, 10);
  const currentWeek = getISOWeekInfo(new Date());

  const todaySales = bills
    .filter((b) => String(b.bill_date).slice(0, 10) === today)
    .reduce((sum, b) => sum + Number(b.total_amount || 0), 0);

  const nowMs = Date.now();
  const soonMs = nowMs + 30 * 86400000;
  const expiringSoon = medicines.filter((m) => {
    if (!m.expiry_date) return false;
    const t = new Date(m.expiry_date).getTime();
    return t >= nowMs && t <= soonMs;
  }).length;

  const updatedThisWeek = history.some(
    (h) => h.iso_year === currentWeek.isoYear && h.iso_week === currentWeek.isoWeek
  );

  // Medicine Distribution strictly for THIS pharmacy only (Tablets, Capsules, Syrups, Injections, Other)
  const order = ['Tablets', 'Capsules', 'Syrups', 'Injections', 'Other'];
  const bucket = new Map(order.map((k) => [k, { label: k, count: 0, units: 0 }]));
  for (const m of medicines) {
    const type = classifyMedicineType(m);
    const entry = bucket.get(type);
    entry.count += 1;
    entry.units += Number(m.quantity || 0);
  }
  const medicineDistribution = order.map((k) => {
    const e = bucket.get(k);
    return {
      ...e,
      percent: medicines.length > 0 ? Math.round((e.count / medicines.length) * 100) : 0,
    };
  });

  // Last 7 days daily sales series for THIS pharmacy only
  const dayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const salesSeries = [];
  for (let i = 6; i >= 0; i--) {
    const d = new Date(Date.now() - i * 86400000);
    const ymd = d.toISOString().slice(0, 10);
    const dayBills = bills.filter((b) => String(b.bill_date).slice(0, 10) === ymd);
    const amount = dayBills.reduce((s, b) => s + Number(b.total_amount || 0), 0);
    salesSeries.push({
      date: ymd,
      label: dayNames[d.getUTCDay()],
      amount: Number(amount.toFixed(2)),
      billsCount: dayBills.length,
    });
  }
  const weekSalesTotal = Number(
    salesSeries.reduce((s, x) => s + x.amount, 0).toFixed(2)
  );

  return {
    pharmacy: pharmacy
      ? {
          ...pharmacy,
          public_url: `https://${pharmacy.slug}.${env.appDomain}`,
        }
      : null,
    stats: {
      totalMedicines: medicines.length,
      totalUnitsInStock: medicines.reduce((s, m) => s + Number(m.quantity || 0), 0),
      lowStockCount: medicines.filter((m) => Number(m.quantity) <= Number(m.low_stock_threshold)).length,
      expiringSoonCount: expiringSoon,
      todaySales: Number(todaySales.toFixed(2)),
      todayBillsCount: bills.filter((b) => String(b.bill_date).slice(0, 10) === today).length,
      totalBillsCount: bills.length,
      weekSalesTotal,
      updatedThisWeek,
    },
    currentWeek,
    salesSeries,
    medicineDistribution,
    recentBills: bills.slice(0, 12),
    recentHistory: history,
  };
}

// ============================================================================
// SUPPLIERS (Owner Pharmacy Scoped)
// ============================================================================
async function listSuppliers(pharmacyId) {
  if (useMock()) {
    return (getMock().state.suppliers || []).filter((s) => s.pharmacy_id === pharmacyId);
  }
  const res = await query(
    `SELECT * FROM suppliers WHERE pharmacy_id = $1 ORDER BY created_at DESC`,
    [pharmacyId]
  );
  return res.rows;
}

async function createSupplier(pharmacyId, { supplier_name, shop_name, phone }) {
  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.suppliers) state.suppliers = [];
    const entry = {
      id: uuid(),
      pharmacy_id: pharmacyId,
      supplier_name: supplier_name.trim(),
      shop_name: shop_name.trim(),
      phone: phone.trim(),
      created_at: new Date().toISOString(),
    };
    state.suppliers.unshift(entry);
    return entry;
  }
  const res = await query(
    `INSERT INTO suppliers (pharmacy_id, supplier_name, shop_name, phone)
     VALUES ($1,$2,$3,$4) RETURNING *`,
    [pharmacyId, supplier_name.trim(), shop_name.trim(), phone.trim()]
  );
  return res.rows[0];
}

async function deleteSupplier(pharmacyId, supplierId) {
  if (useMock()) {
    const list = getMock().state.suppliers || [];
    const idx = list.findIndex((s) => s.id === supplierId && s.pharmacy_id === pharmacyId);
    if (idx === -1) return null;
    const [removed] = list.splice(idx, 1);
    return removed;
  }
  const res = await query(
    `DELETE FROM suppliers WHERE id = $1 AND pharmacy_id = $2 RETURNING *`,
    [supplierId, pharmacyId]
  );
  return res.rows[0] || null;
}

// ============================================================================
// STAFF, DAILY ATTENDANCE & SALARY RECORDS (Owner Pharmacy Scoped)
// ============================================================================
async function listStaff(pharmacyId) {
  if (useMock()) {
    return (getMock().state.staff_members || []).filter(
      (s) => s.pharmacy_id === pharmacyId && s.is_active
    );
  }
  const res = await query(
    `SELECT * FROM staff_members WHERE pharmacy_id = $1 AND is_active = TRUE ORDER BY created_at DESC`,
    [pharmacyId]
  );
  return res.rows;
}

async function createStaff(pharmacyId, { name, role_title, phone, monthly_salary }) {
  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.staff_members) state.staff_members = [];
    const entry = {
      id: uuid(),
      pharmacy_id: pharmacyId,
      name: name.trim(),
      role_title: (role_title || 'Assistant').trim(),
      phone: phone.trim(),
      monthly_salary: Number(monthly_salary || 0),
      is_active: true,
      created_at: new Date().toISOString(),
    };
    state.staff_members.unshift(entry);
    return entry;
  }
  const res = await query(
    `INSERT INTO staff_members (pharmacy_id, name, role_title, phone, monthly_salary)
     VALUES ($1,$2,$3,$4,$5) RETURNING *`,
    [pharmacyId, name.trim(), (role_title || 'Assistant').trim(), phone.trim(), Number(monthly_salary || 0)]
  );
  return res.rows[0];
}

async function deleteStaff(pharmacyId, staffId) {
  if (useMock()) {
    const s = (getMock().state.staff_members || []).find(
      (x) => x.id === staffId && x.pharmacy_id === pharmacyId
    );
    if (!s) return null;
    s.is_active = false;
    return s;
  }
  const res = await query(
    `UPDATE staff_members SET is_active = FALSE WHERE id = $1 AND pharmacy_id = $2 RETURNING *`,
    [staffId, pharmacyId]
  );
  return res.rows[0] || null;
}

async function listAttendance(pharmacyId, date) {
  const targetDate = date || new Date().toISOString().slice(0, 10);
  if (useMock()) {
    const { state } = getMock();
    const staff = (state.staff_members || []).filter(
      (s) => s.pharmacy_id === pharmacyId && s.is_active
    );
    const records = (state.staff_attendance || []).filter(
      (a) => a.pharmacy_id === pharmacyId && a.attendance_date === targetDate
    );
    return staff.map((s) => {
      const hit = records.find((r) => r.staff_id === s.id);
      return {
        staff_id: s.id,
        name: s.name,
        role_title: s.role_title,
        attendance_date: targetDate,
        status: hit?.status || null,
        marked_at: hit?.marked_at || null,
      };
    });
  }
  const res = await query(
    `SELECT s.id AS staff_id, s.name, s.role_title, $2::date AS attendance_date,
            a.status, a.marked_at
       FROM staff_members s
       LEFT JOIN staff_attendance a ON a.staff_id = s.id AND a.attendance_date = $2::date
      WHERE s.pharmacy_id = $1 AND s.is_active = TRUE
      ORDER BY s.name ASC`,
    [pharmacyId, targetDate]
  );
  return res.rows;
}

async function markAttendance(pharmacyId, { staff_id, attendance_date, status }) {
  const date = attendance_date || new Date().toISOString().slice(0, 10);
  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.staff_attendance) state.staff_attendance = [];
    let row = state.staff_attendance.find(
      (a) => a.staff_id === staff_id && a.pharmacy_id === pharmacyId && a.attendance_date === date
    );
    if (row) {
      row.status = status;
      row.marked_at = new Date().toISOString();
    } else {
      row = {
        id: uuid(),
        pharmacy_id: pharmacyId,
        staff_id,
        attendance_date: date,
        status,
        marked_at: new Date().toISOString(),
      };
      state.staff_attendance.push(row);
    }
    return row;
  }
  const res = await query(
    `INSERT INTO staff_attendance (pharmacy_id, staff_id, attendance_date, status, marked_at)
     VALUES ($1,$2,$3::date,$4,NOW())
     ON CONFLICT (staff_id, attendance_date)
     DO UPDATE SET status = EXCLUDED.status, marked_at = NOW()
     RETURNING *`,
    [pharmacyId, staff_id, date, status]
  );
  return res.rows[0];
}

async function listSalaries(pharmacyId) {
  if (useMock()) {
    const { state } = getMock();
    return (state.staff_salaries || [])
      .filter((s) => s.pharmacy_id === pharmacyId)
      .map((s) => ({
        ...s,
        staff_name: (state.staff_members || []).find((m) => m.id === s.staff_id)?.name || 'Staff',
      }))
      .sort((a, b) => String(b.salary_month).localeCompare(String(a.salary_month)));
  }
  const res = await query(
    `SELECT ss.*, sm.name AS staff_name
       FROM staff_salaries ss
       JOIN staff_members sm ON sm.id = ss.staff_id
      WHERE ss.pharmacy_id = $1
      ORDER BY ss.salary_month DESC, ss.created_at DESC`,
    [pharmacyId]
  );
  return res.rows;
}

async function upsertSalaryRecord(pharmacyId, data) {
  const paidDate = data.status === 'PAID'
    ? (data.paid_date || new Date().toISOString().slice(0, 10))
    : null;
  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.staff_salaries) state.staff_salaries = [];
    let row = state.staff_salaries.find(
      (s) =>
        s.pharmacy_id === pharmacyId &&
        s.staff_id === data.staff_id &&
        s.salary_month === data.salary_month
    );
    if (row) {
      row.amount = Number(data.amount);
      row.status = data.status;
      row.paid_date = paidDate;
      row.payment_mode = data.payment_mode || row.payment_mode || 'CASH';
      row.notes = data.notes || null;
    } else {
      row = {
        id: uuid(),
        pharmacy_id: pharmacyId,
        staff_id: data.staff_id,
        salary_month: data.salary_month,
        amount: Number(data.amount),
        status: data.status || 'PENDING',
        paid_date: paidDate,
        payment_mode: data.payment_mode || 'CASH',
        notes: data.notes || null,
        created_at: new Date().toISOString(),
      };
      state.staff_salaries.unshift(row);
    }
    return {
      ...row,
      staff_name: (state.staff_members || []).find((m) => m.id === row.staff_id)?.name || 'Staff',
    };
  }
  const res = await query(
    `INSERT INTO staff_salaries (pharmacy_id, staff_id, salary_month, amount, status, paid_date, payment_mode, notes)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
     ON CONFLICT (staff_id, salary_month)
     DO UPDATE SET amount = EXCLUDED.amount, status = EXCLUDED.status, paid_date = EXCLUDED.paid_date, payment_mode = EXCLUDED.payment_mode, notes = EXCLUDED.notes
     RETURNING *`,
    [pharmacyId, data.staff_id, data.salary_month, Number(data.amount), data.status || 'PENDING', paidDate, data.payment_mode || 'CASH', data.notes || null]
  );
  return res.rows[0];
}

// ============================================================================
// PERMANENT ACCOUNT DELETION REQUEST (Disables owner & alerts Super Admin)
// ============================================================================
async function requestAccountDeletion({ userId, pharmacyId, reason = 'Owner requested permanent deletion' }) {
  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.account_deletion_requests) state.account_deletion_requests = [];
    const user = state.users.find((u) => u.id === userId);
    const pharma = state.pharmacies.find((p) => p.id === pharmacyId);
    if (user) user.is_active = false;
    if (pharma) {
      pharma.is_active = false;
      pharma.subdomain_status = 'SUSPENDED';
    }
    const reqEntry = {
      id: uuid(),
      pharmacy_id: pharmacyId,
      user_id: userId,
      pharmacy_name: pharma?.name || 'Pharmacy',
      owner_name: user?.full_name || 'Owner',
      reason,
      status: 'PENDING',
      requested_at: new Date().toISOString(),
    };
    state.account_deletion_requests.unshift(reqEntry);
    return reqEntry;
  }

  return withTransaction(async (client) => {
    const uRes = await client.query('UPDATE users SET is_active = FALSE, updated_at = NOW() WHERE id = $1 RETURNING full_name', [userId]);
    const pRes = await client.query(
      `UPDATE pharmacies SET is_active = FALSE, subdomain_status = 'SUSPENDED', updated_at = NOW() WHERE id = $1 RETURNING name`,
      [pharmacyId]
    );
    const dRes = await client.query(
      `INSERT INTO account_deletion_requests (pharmacy_id, user_id, pharmacy_name, owner_name, reason, status)
       VALUES ($1,$2,$3,$4,$5,'PENDING') RETURNING *`,
      [pharmacyId, userId, pRes.rows[0]?.name || 'Pharmacy', uRes.rows[0]?.full_name || 'Owner', reason]
    );
    return dRes.rows[0];
  });
}

async function getAttendanceSummary(pharmacyId, { from, to }) {
  const now = new Date();
  const defaultFrom = `${now.getUTCFullYear()}-${String(now.getUTCMonth() + 1).padStart(2, '0')}-01`;
  const defaultTo = now.toISOString().slice(0, 10);
  const startDate = /^\d{4}-\d{2}-\d{2}$/.test(String(from || '')) ? from : defaultFrom;
  const endDate = /^\d{4}-\d{2}-\d{2}$/.test(String(to || '')) ? to : defaultTo;

  const staffList = await listStaff(pharmacyId);
  let records = [];
  if (useMock()) {
    records = (getMock().state.staff_attendance || []).filter(
      (a) =>
        a.pharmacy_id === pharmacyId &&
        a.attendance_date >= startDate &&
        a.attendance_date <= endDate
    );
  } else {
    const res = await query(
      `SELECT staff_id, attendance_date::text AS attendance_date, status, marked_at
         FROM staff_attendance
        WHERE pharmacy_id = $1 AND attendance_date BETWEEN $2::date AND $3::date
        ORDER BY attendance_date DESC`,
      [pharmacyId, startDate, endDate]
    );
    records = res.rows;
  }

  const summary = staffList.map((s) => {
    const mine = records
      .filter((r) => r.staff_id === s.id)
      .sort((a, b) => String(b.attendance_date).localeCompare(String(a.attendance_date)));
    const presentCount = mine.filter((r) => r.status === 'PRESENT').length;
    const halfDayCount = mine.filter((r) => r.status === 'HALF_DAY').length;
    const absentCount = mine.filter((r) => r.status === 'ABSENT').length;
    const totalMarked = mine.length;
    const attendancePercent = totalMarked > 0
      ? Math.round(((presentCount + halfDayCount * 0.5) / totalMarked) * 100)
      : 0;
    return {
      staff_id: s.id,
      name: s.name,
      role_title: s.role_title,
      monthly_salary: s.monthly_salary,
      presentCount,
      halfDayCount,
      absentCount,
      totalMarked,
      attendancePercent,
      records: mine.map((r) => ({ date: r.attendance_date, status: r.status })),
    };
  });

  return { from: startDate, to: endDate, summary };
}

// ============================================================================
// DAILY SALES REGISTER & NIGHTLY 10:00 PM IST AUTO-STOCK SYNC
// ============================================================================
function getIstDateString(date = new Date()) {
  // en-CA outputs YYYY-MM-DD cleanly
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Kolkata',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(date);
}

async function listMedicinesWithAvailable(pharmacyId, { search = '' } = {}) {
  const meds = await listMedicines(pharmacyId, { search });
  let pendingMap = new Map();

  if (useMock()) {
    const entries = getMock().state.daily_sales_entries || [];
    for (const e of entries) {
      if (e.pharmacy_id === pharmacyId && e.sync_status === 'PENDING') {
        pendingMap.set(e.medicine_id, (pendingMap.get(e.medicine_id) || 0) + Number(e.sold_qty || 0));
      }
    }
  } else {
    const res = await query(
      `SELECT medicine_id, COALESCE(SUM(sold_qty), 0)::int AS pending_qty
         FROM daily_sales_entries
        WHERE pharmacy_id = $1 AND sync_status = 'PENDING'
        GROUP BY medicine_id`,
      [pharmacyId]
    );
    for (const row of res.rows) {
      pendingMap.set(row.medicine_id, Number(row.pending_qty || 0));
    }
  }

  return meds.map((m) => {
    const stockQty = Number(m.quantity || 0);
    const pendingSoldQty = pendingMap.get(m.id) || 0;
    const availableQty = Math.max(0, stockQty - pendingSoldQty);
    const unitPrice = Number(m.selling_price || 0) > 0
      ? Number(m.selling_price)
      : Number(m.mrp || 0);
    return {
      id: m.id,
      name: m.name,
      brand_name: m.brand_name,
      generic_name: m.generic_name,
      category: m.category || 'Tablet',
      unit: m.unit || 'Strip',
      batch_no: m.batch_no,
      mrp: Number(m.mrp || 0),
      selling_price: Number(m.selling_price || 0),
      unit_price: unitPrice,
      stock_qty: stockQty,
      pending_sold_qty: pendingSoldQty,
      available_qty: availableQty,
      expiry_date: m.expiry_date,
    };
  });
}

async function listDailySalesDates(pharmacyId, limit = 30) {
  if (useMock()) {
    const grouped = new Map();
    for (const e of getMock().state.daily_sales_entries || []) {
      if (e.pharmacy_id !== pharmacyId) continue;
      const key = e.entry_date;
      if (!grouped.has(key)) {
        grouped.set(key, { entry_date: key, entry_count: 0, units_sold: 0, pending_count: 0 });
      }
      const g = grouped.get(key);
      g.entry_count += 1;
      g.units_sold += Number(e.sold_qty || 0);
      if (e.sync_status === 'PENDING') g.pending_count += 1;
    }
    return [...grouped.values()]
      .sort((a, b) => String(b.entry_date).localeCompare(String(a.entry_date)))
      .slice(0, limit);
  }

  const res = await query(
    `SELECT entry_date::text AS entry_date,
            COUNT(*)::int AS entry_count,
            COALESCE(SUM(sold_qty), 0)::int AS units_sold,
            COUNT(*) FILTER (WHERE sync_status = 'PENDING')::int AS pending_count
       FROM daily_sales_entries
      WHERE pharmacy_id = $1
      GROUP BY entry_date
      ORDER BY entry_date DESC
      LIMIT $2`,
    [pharmacyId, limit]
  );
  return res.rows;
}

async function listDailySalesEntries(pharmacyId, { date = null, search = '' } = {}) {
  const targetDate = /^\d{4}-\d{2}-\d{2}$/.test(String(date || ''))
    ? String(date)
    : getIstDateString();
  const q = String(search || '').trim().toLowerCase();

  let entries = [];
  if (useMock()) {
    entries = (getMock().state.daily_sales_entries || [])
      .filter((e) => {
        if (e.pharmacy_id !== pharmacyId || e.entry_date !== targetDate) return false;
        if (q) {
          const hit =
            (e.medicine_name_snapshot || '').toLowerCase().includes(q) ||
            (e.medicine_type_snapshot || '').toLowerCase().includes(q);
          if (!hit) return false;
        }
        return true;
      })
      .sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)));
  } else {
    const params = [pharmacyId, targetDate];
    let sql = `SELECT id, pharmacy_id, bill_group_id, bill_no, customer_name,
                      medicine_id, entry_date::text AS entry_date,
                      medicine_name_snapshot, medicine_type_snapshot, unit_snapshot,
                      stock_before, sold_qty, stock_after_preview,
                      unit_price_snapshot, total_price, sync_status,
                      created_by, created_at, updated_at, synced_at
                 FROM daily_sales_entries
                WHERE pharmacy_id = $1 AND entry_date = $2::date`;
    if (q) {
      params.push(`%${q}%`);
      sql += ` AND (medicine_name_snapshot ILIKE $3 OR medicine_type_snapshot ILIKE $3 OR COALESCE(customer_name, '') ILIKE $3 OR COALESCE(bill_no, '') ILIKE $3)`;
    }
    sql += ' ORDER BY created_at DESC';
    const res = await query(sql, params);
    entries = res.rows;
  }

  const totalEntries = entries.length;
  const totalUnitsSold = entries.reduce((sum, e) => sum + Number(e.sold_qty || 0), 0);
  const totalAmount = Number(
    entries.reduce((sum, e) => sum + Number(e.total_price || 0), 0).toFixed(2)
  );
  const pendingRows = entries.filter((e) => e.sync_status === 'PENDING');
  const pendingCount = pendingRows.length;
  const pendingUnits = pendingRows.reduce((sum, e) => sum + Number(e.sold_qty || 0), 0);
  const syncedCount = totalEntries - pendingCount;

  const recentDates = await listDailySalesDates(pharmacyId, 14);
  const lastSyncRun = await getLastSyncRun();
  const pharmacyRow = await getPharmacyById(pharmacyId);
  const pharmacy = pharmacyRow
    ? {
        id: pharmacyRow.id,
        name: pharmacyRow.name,
        owner_name: pharmacyRow.owner_name,
        contact_no: pharmacyRow.contact_no,
        address: pharmacyRow.address,
        city: pharmacyRow.city,
        state: pharmacyRow.state,
        pincode: pharmacyRow.pincode,
        license_no: pharmacyRow.license_no,
        shop_registration_no: pharmacyRow.shop_registration_no,
        slug: pharmacyRow.slug,
      }
    : null;

  const billMap = new Map();
  for (const e of entries) {
    const groupId = e.bill_group_id || e.id;
    const rawId = String(groupId).replace(/-/g, '').toUpperCase();
    const fallbackNo = `PH-${String(e.entry_date || '').replace(/-/g, '')}-${rawId.slice(-6)}`;
    if (!billMap.has(groupId)) {
      billMap.set(groupId, {
        bill_group_id: groupId,
        bill_no: e.bill_no || fallbackNo,
        customer_name: e.customer_name || 'Walk-in Customer',
        entry_date: e.entry_date,
        created_at: e.created_at,
        item_count: 0,
        total_qty: 0,
        total_amount: 0,
        pending_count: 0,
        items: [],
      });
    }
    const b = billMap.get(groupId);
    b.items.push(e);
    b.item_count += 1;
    b.total_qty += Number(e.sold_qty || 0);
    b.total_amount = Number((b.total_amount + Number(e.total_price || 0)).toFixed(2));
    if (e.sync_status === 'PENDING') b.pending_count += 1;
  }

  const bills = [...billMap.values()]
    .map((b) => ({
      ...b,
      sync_status: b.pending_count > 0 ? 'PENDING' : 'SYNCED',
      all_pending: b.pending_count === b.item_count,
    }))
    .sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)));

  return {
    date: targetDate,
    todayIst: getIstDateString(),
    syncSchedule: '22:00 IST',
    pharmacy,
    entries,
    bills,
    summary: {
      totalBills: bills.length,
      totalEntries,
      totalUnitsSold,
      totalAmount,
      pendingCount,
      pendingUnits,
      syncedCount,
    },
    recentDates,
    lastSyncRun,
  };
}

async function getLastSyncRun() {
  if (useMock()) {
    const runs = getMock().state.nightly_stock_sync_runs || [];
    return runs[0] || null;
  }
  const res = await query(
    `SELECT * FROM nightly_stock_sync_runs ORDER BY executed_at DESC LIMIT 1`
  );
  return res.rows[0] || null;
}

function makeBillNo(entryDate, groupId) {
  const datePart = String(entryDate || '').replace(/-/g, '');
  const shortId = String(groupId || '').replace(/-/g, '').toUpperCase().slice(-6);
  return `PH-${datePart}-${shortId}`;
}

async function createDailySalesBill(pharmacyId, { items, entry_date, customer_name }, actorId) {
  if (!Array.isArray(items) || items.length === 0) {
    const err = new Error('Add at least one medicine item to the bill.');
    err.status = 400;
    throw err;
  }
  const targetDate = /^\d{4}-\d{2}-\d{2}$/.test(String(entry_date || ''))
    ? String(entry_date)
    : getIstDateString();
  const safeCustomer = String(customer_name || '').trim() || 'Walk-in Customer';

  const medsWithAvail = await listMedicinesWithAvailable(pharmacyId);
  const medById = new Map(medsWithAvail.map((m) => [m.id, m]));

  // Aggregate total requested qty per medicine to prevent overselling inside one bill
  const requestedTotals = new Map();
  const normalizedItems = [];
  for (const raw of items) {
    const qty = Number(raw.sold_qty || 0);
    if (!Number.isInteger(qty) || qty <= 0) {
      const err = new Error('Each medicine quantity must be a positive whole number.');
      err.status = 400;
      throw err;
    }
    const med = medById.get(raw.medicine_id);
    if (!med) {
      const err = new Error('One of the selected medicines was not found in your inventory.');
      err.status = 404;
      throw err;
    }
    const newTotal = (requestedTotals.get(med.id) || 0) + qty;
    if (newTotal > med.available_qty) {
      const err = new Error(
        `Only ${med.available_qty} ${med.unit} of "${med.name}" available (Stock: ${med.stock_qty}, Pending sold: ${med.pending_sold_qty}).`
      );
      err.status = 400;
      throw err;
    }
    requestedTotals.set(med.id, newTotal);
    normalizedItems.push({ med, qty });
  }

  const crypto = require('crypto');
  const billGroupId = useMock() ? getMock().uuid() : crypto.randomUUID();
  const billNo = makeBillNo(targetDate, billGroupId);
  const nowIso = new Date().toISOString();

  // Track running available qty inside this bill so duplicate lines show accurate before/after
  const runningAvail = new Map();
  for (const [id, med] of medById.entries()) {
    runningAvail.set(id, med.available_qty);
  }

  const createdEntries = [];
  let grandTotal = 0;
  let totalQty = 0;

  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.daily_sales_entries) state.daily_sales_entries = [];
    for (const { med, qty } of normalizedItems) {
      const stockBefore = runningAvail.get(med.id);
      const stockAfterPreview = stockBefore - qty;
      runningAvail.set(med.id, stockAfterPreview);

      const unitPriceSnapshot = Number(med.unit_price || med.mrp || 0);
      const totalPrice = Number((qty * unitPriceSnapshot).toFixed(2));
      grandTotal = Number((grandTotal + totalPrice).toFixed(2));
      totalQty += qty;

      const entry = {
        id: uuid(),
        pharmacy_id: pharmacyId,
        bill_group_id: billGroupId,
        bill_no: billNo,
        customer_name: safeCustomer,
        medicine_id: med.id,
        entry_date: targetDate,
        medicine_name_snapshot: med.name,
        medicine_type_snapshot: med.category || 'Tablet',
        unit_snapshot: med.unit || 'Strip',
        stock_before: stockBefore,
        sold_qty: qty,
        stock_after_preview: stockAfterPreview,
        unit_price_snapshot: unitPriceSnapshot,
        total_price: totalPrice,
        sync_status: 'PENDING',
        created_by: actorId,
        created_at: nowIso,
        updated_at: nowIso,
        synced_at: null,
      };
      state.daily_sales_entries.unshift(entry);
      createdEntries.push(entry);
    }
  } else {
    await withTransaction(async (client) => {
      for (const { med, qty } of normalizedItems) {
        const stockBefore = runningAvail.get(med.id);
        const stockAfterPreview = stockBefore - qty;
        runningAvail.set(med.id, stockAfterPreview);

        const unitPriceSnapshot = Number(med.unit_price || med.mrp || 0);
        const totalPrice = Number((qty * unitPriceSnapshot).toFixed(2));
        grandTotal = Number((grandTotal + totalPrice).toFixed(2));
        totalQty += qty;

        const res = await client.query(
          `INSERT INTO daily_sales_entries
             (pharmacy_id, bill_group_id, bill_no, customer_name, medicine_id, entry_date,
              medicine_name_snapshot, medicine_type_snapshot, unit_snapshot,
              stock_before, sold_qty, stock_after_preview, unit_price_snapshot, total_price,
              sync_status, created_by)
           VALUES ($1,$2::uuid,$3,$4,$5,$6::date,$7,$8,$9,$10,$11,$12,$13,$14,'PENDING',$15)
           RETURNING id, pharmacy_id, bill_group_id, bill_no, customer_name, medicine_id,
                     entry_date::text AS entry_date,
                     medicine_name_snapshot, medicine_type_snapshot, unit_snapshot,
                     stock_before, sold_qty, stock_after_preview,
                     unit_price_snapshot, total_price, sync_status,
                     created_by, created_at, updated_at, synced_at`,
          [
            pharmacyId,
            billGroupId,
            billNo,
            safeCustomer,
            med.id,
            targetDate,
            med.name,
            med.category || 'Tablet',
            med.unit || 'Strip',
            stockBefore,
            qty,
            stockAfterPreview,
            unitPriceSnapshot,
            totalPrice,
            actorId,
          ]
        );
        createdEntries.push(res.rows[0]);
      }
    });
  }

  return {
    bill_group_id: billGroupId,
    bill_no: billNo,
    customer_name: safeCustomer,
    entry_date: targetDate,
    created_at: nowIso,
    item_count: createdEntries.length,
    total_qty: totalQty,
    total_amount: grandTotal,
    sync_status: 'PENDING',
    all_pending: true,
    items: createdEntries,
  };
}

async function createDailySalesEntry(pharmacyId, { medicine_id, sold_qty, entry_date, customer_name }, actorId) {
  const bill = await createDailySalesBill(
    pharmacyId,
    { entry_date, customer_name, items: [{ medicine_id, sold_qty }] },
    actorId
  );
  return bill.items[0];
}

async function deleteDailySalesBill(pharmacyId, billGroupId) {
  if (useMock()) {
    const list = getMock().state.daily_sales_entries || [];
    const matching = list.filter(
      (e) => e.pharmacy_id === pharmacyId && (e.bill_group_id === billGroupId || e.id === billGroupId)
    );
    if (!matching.length) return null;
    if (matching.some((e) => e.sync_status !== 'PENDING')) {
      const err = new Error('Synced entries cannot be deleted.');
      err.status = 400;
      throw err;
    }
    const ids = new Set(matching.map((e) => e.id));
    getMock().state.daily_sales_entries = list.filter((e) => !ids.has(e.id));
    return { removedCount: matching.length, bill_group_id: billGroupId };
  }

  const check = await query(
    `SELECT id, sync_status FROM daily_sales_entries
      WHERE pharmacy_id = $1 AND (bill_group_id::text = $2 OR id::text = $2)`,
    [pharmacyId, billGroupId]
  );
  if (!check.rows.length) return null;
  if (check.rows.some((r) => r.sync_status !== 'PENDING')) {
    const err = new Error('Synced entries cannot be deleted.');
    err.status = 400;
    throw err;
  }
  const del = await query(
    `DELETE FROM daily_sales_entries
      WHERE pharmacy_id = $1 AND (bill_group_id::text = $2 OR id::text = $2) AND sync_status = 'PENDING'`,
    [pharmacyId, billGroupId]
  );
  return { removedCount: del.rowCount, bill_group_id: billGroupId };
}

async function updateDailySalesEntry(pharmacyId, entryId, { sold_qty }) {
  const newQty = Number(sold_qty || 0);
  if (!Number.isInteger(newQty) || newQty <= 0) {
    const err = new Error('Sold quantity must be a positive whole number.');
    err.status = 400;
    throw err;
  }

  let existing = null;
  if (useMock()) {
    existing = (getMock().state.daily_sales_entries || []).find(
      (e) => e.id === entryId && e.pharmacy_id === pharmacyId
    );
  } else {
    const r = await query(
      `SELECT * FROM daily_sales_entries WHERE id = $1 AND pharmacy_id = $2 LIMIT 1`,
      [entryId, pharmacyId]
    );
    existing = r.rows[0] || null;
  }

  if (!existing) {
    const err = new Error('Entry not found.');
    err.status = 404;
    throw err;
  }
  if (existing.sync_status !== 'PENDING') {
    const err = new Error('Already synced entries cannot be edited.');
    err.status = 400;
    throw err;
  }

  const medsWithAvail = await listMedicinesWithAvailable(pharmacyId);
  const med = medsWithAvail.find((m) => m.id === existing.medicine_id);
  const maxAllowed = (med ? med.available_qty : 0) + Number(existing.sold_qty || 0);
  if (med && newQty > maxAllowed) {
    const err = new Error(`Only ${maxAllowed} ${existing.unit_snapshot} available for this entry.`);
    err.status = 400;
    throw err;
  }

  const newAfter = Math.max(0, Number(existing.stock_before) - newQty);
  const unitPrice = Number(existing.unit_price_snapshot || (med ? med.unit_price || med.mrp : 0) || 0);
  const newTotalPrice = Number((newQty * unitPrice).toFixed(2));

  if (useMock()) {
    existing.sold_qty = newQty;
    existing.stock_after_preview = newAfter;
    existing.unit_price_snapshot = unitPrice;
    existing.total_price = newTotalPrice;
    existing.updated_at = new Date().toISOString();
    return existing;
  }

  const res = await query(
    `UPDATE daily_sales_entries
        SET sold_qty = $1, stock_after_preview = $2,
            unit_price_snapshot = $3, total_price = $4, updated_at = NOW()
      WHERE id = $5 AND pharmacy_id = $6 AND sync_status = 'PENDING'
      RETURNING id, pharmacy_id, medicine_id, entry_date::text AS entry_date,
                medicine_name_snapshot, medicine_type_snapshot, unit_snapshot,
                stock_before, sold_qty, stock_after_preview,
                unit_price_snapshot, total_price, sync_status,
                created_by, created_at, updated_at, synced_at`,
    [newQty, newAfter, unitPrice, newTotalPrice, entryId, pharmacyId]
  );
  return res.rows[0] || null;
}

async function deleteDailySalesEntry(pharmacyId, entryId) {
  if (useMock()) {
    const list = getMock().state.daily_sales_entries || [];
    const idx = list.findIndex((e) => e.id === entryId && e.pharmacy_id === pharmacyId);
    if (idx === -1) return null;
    if (list[idx].sync_status !== 'PENDING') {
      const err = new Error('Already synced entries cannot be deleted.');
      err.status = 400;
      throw err;
    }
    const [removed] = list.splice(idx, 1);
    return removed;
  }

  const check = await query(
    `SELECT sync_status FROM daily_sales_entries WHERE id = $1 AND pharmacy_id = $2 LIMIT 1`,
    [entryId, pharmacyId]
  );
  if (!check.rows[0]) return null;
  if (check.rows[0].sync_status !== 'PENDING') {
    const err = new Error('Already synced entries cannot be deleted.');
    err.status = 400;
    throw err;
  }

  const res = await query(
    `DELETE FROM daily_sales_entries WHERE id = $1 AND pharmacy_id = $2 AND sync_status = 'PENDING' RETURNING *`,
    [entryId, pharmacyId]
  );
  return res.rows[0] || null;
}

async function syncPendingDailySales({
  pharmacyId = null,
  maxDate = null,
  triggerSource = 'scheduled_10pm',
  actorId = null,
} = {}) {
  const cutoffDate = /^\d{4}-\d{2}-\d{2}$/.test(String(maxDate || ''))
    ? String(maxDate)
    : getIstDateString();
  const nowIso = new Date().toISOString();

  if (useMock()) {
    const { state, uuid } = getMock();
    if (!state.daily_sales_entries) state.daily_sales_entries = [];
    if (!state.nightly_stock_sync_runs) state.nightly_stock_sync_runs = [];

    const pending = state.daily_sales_entries.filter(
      (e) =>
        e.sync_status === 'PENDING' &&
        e.entry_date <= cutoffDate &&
        (!pharmacyId || e.pharmacy_id === pharmacyId)
    );

    if (!pending.length) {
      return {
        runDate: cutoffDate,
        pharmaciesProcessed: 0,
        entriesSynced: 0,
        unitsDeducted: 0,
        affectedPharmacies: [],
      };
    }

    const byPharmacy = new Map();
    const byMedicine = new Map();
    let unitsDeducted = 0;

    for (const e of pending) {
      if (!byPharmacy.has(e.pharmacy_id)) {
        byPharmacy.set(e.pharmacy_id, { entries: 0, units: 0 });
      }
      const pStat = byPharmacy.get(e.pharmacy_id);
      pStat.entries += 1;
      pStat.units += Number(e.sold_qty || 0);
      unitsDeducted += Number(e.sold_qty || 0);

      const mKey = `${e.pharmacy_id}:${e.medicine_id}`;
      byMedicine.set(mKey, (byMedicine.get(mKey) || 0) + Number(e.sold_qty || 0));

      e.sync_status = 'SYNCED';
      e.synced_at = nowIso;
      e.updated_at = nowIso;
    }

    for (const [mKey, soldSum] of byMedicine.entries()) {
      const [pid, mid] = mKey.split(':');
      const med = state.medicines.find((m) => m.id === mid && m.pharmacy_id === pid);
      if (med) {
        med.quantity = Math.max(0, Number(med.quantity || 0) - soldSum);
        med.updated_at = nowIso;
      }
    }

    const affectedPharmacies = [];
    for (const [pid, stats] of byPharmacy.entries()) {
      const ph = state.pharmacies.find((p) => p.id === pid);
      await recordWeeklyMedicineUpdate({
        pharmacyId: pid,
        actorId: actorId || null,
        modifiedDelta: stats.entries,
        summary: `Daily sales auto-sync: ${stats.entries} entries (${stats.units} units deducted)`,
      });
      affectedPharmacies.push({
        pharmacyId: pid,
        pharmacyName: ph?.name || 'Pharmacy',
        slug: ph?.slug || '',
        entriesSynced: stats.entries,
        unitsDeducted: stats.units,
      });
    }

    const run = {
      id: uuid(),
      run_date: cutoffDate,
      pharmacies_processed: affectedPharmacies.length,
      entries_synced: pending.length,
      units_deducted: unitsDeducted,
      status: 'SUCCESS',
      trigger_source: triggerSource,
      error_log: null,
      executed_at: nowIso,
    };
    state.nightly_stock_sync_runs.unshift(run);

    return {
      runDate: cutoffDate,
      pharmaciesProcessed: affectedPharmacies.length,
      entriesSynced: pending.length,
      unitsDeducted,
      affectedPharmacies,
      run,
    };
  }

  return withTransaction(async (client) => {
    const params = [cutoffDate];
    let filterSql = `sync_status = 'PENDING' AND entry_date <= $1::date`;
    if (pharmacyId) {
      params.push(pharmacyId);
      filterSql += ` AND pharmacy_id = $2`;
    }

    const pendingRes = await client.query(
      `SELECT id, pharmacy_id, medicine_id, sold_qty
         FROM daily_sales_entries
        WHERE ${filterSql}
        FOR UPDATE`,
      params
    );

    if (!pendingRes.rows.length) {
      return {
        runDate: cutoffDate,
        pharmaciesProcessed: 0,
        entriesSynced: 0,
        unitsDeducted: 0,
        affectedPharmacies: [],
      };
    }

    const byPharmacy = new Map();
    const byMedicine = new Map();
    let unitsDeducted = 0;

    for (const row of pendingRes.rows) {
      const qty = Number(row.sold_qty || 0);
      unitsDeducted += qty;
      if (!byPharmacy.has(row.pharmacy_id)) {
        byPharmacy.set(row.pharmacy_id, { entries: 0, units: 0 });
      }
      const pStat = byPharmacy.get(row.pharmacy_id);
      pStat.entries += 1;
      pStat.units += qty;

      const mKey = `${row.pharmacy_id}:${row.medicine_id}`;
      byMedicine.set(mKey, (byMedicine.get(mKey) || 0) + qty);
    }

    for (const [mKey, soldSum] of byMedicine.entries()) {
      const [pid, mid] = mKey.split(':');
      await client.query(
        `UPDATE medicines
            SET quantity = GREATEST(0, quantity - $1), updated_at = NOW()
          WHERE id = $2 AND pharmacy_id = $3`,
        [soldSum, mid, pid]
      );
    }

    const ids = pendingRes.rows.map((r) => r.id);
    await client.query(
      `UPDATE daily_sales_entries
          SET sync_status = 'SYNCED', synced_at = NOW(), updated_at = NOW()
        WHERE id = ANY($1::uuid[])`,
      [ids]
    );

    const affectedPharmacies = [];
    for (const [pid, stats] of byPharmacy.entries()) {
      const phRes = await client.query('SELECT name, slug FROM pharmacies WHERE id = $1', [pid]);
      const ph = phRes.rows[0];
      await recordWeeklyMedicineUpdate({
        pharmacyId: pid,
        actorId: actorId || null,
        modifiedDelta: stats.entries,
        summary: `Daily sales auto-sync: ${stats.entries} entries (${stats.units} units deducted)`,
      });
      affectedPharmacies.push({
        pharmacyId: pid,
        pharmacyName: ph?.name || 'Pharmacy',
        slug: ph?.slug || '',
        entriesSynced: stats.entries,
        unitsDeducted: stats.units,
      });
    }

    const runRes = await client.query(
      `INSERT INTO nightly_stock_sync_runs
         (run_date, pharmacies_processed, entries_synced, units_deducted, status, trigger_source)
       VALUES ($1::date,$2,$3,$4,'SUCCESS',$5)
       RETURNING *`,
      [cutoffDate, affectedPharmacies.length, pendingRes.rows.length, unitsDeducted, triggerSource]
    );

    return {
      runDate: cutoffDate,
      pharmaciesProcessed: affectedPharmacies.length,
      entriesSynced: pendingRes.rows.length,
      unitsDeducted,
      affectedPharmacies,
      run: runRes.rows[0],
    };
  });
}

// ============================================================================
// PLANS & FEATURE ACCESS (Admin-Configurable with Password Verification)
// ============================================================================
function normalizePlanRow(row) {
  if (!row) return null;
  let features = row.features;
  if (typeof features === 'string') {
    try {
      features = JSON.parse(features);
    } catch (_) {
      features = [];
    }
  }
  return {
    code: row.code,
    name: row.name,
    price_monthly: Number(row.price_monthly || 0),
    description: row.description || '',
    features: Array.isArray(features) ? features : [],
    sort_order: Number(row.sort_order || 0),
    is_active: row.is_active !== false,
    updated_at: row.updated_at || null,
  };
}

async function listPlans() {
  if (useMock()) {
    return [...getMock().state.plans]
      .sort((a, b) => Number(a.sort_order || 0) - Number(b.sort_order || 0))
      .map(normalizePlanRow);
  }
  const res = await query('SELECT * FROM plans ORDER BY sort_order ASC, price_monthly ASC');
  return res.rows.map(normalizePlanRow);
}

async function getPlanByCode(code) {
  const clean = String(code || '').trim().toLowerCase();
  if (!clean) return null;
  if (useMock()) {
    const found = getMock().state.plans.find((p) => p.code.toLowerCase() === clean);
    return normalizePlanRow(found || null);
  }
  const res = await query('SELECT * FROM plans WHERE LOWER(code) = $1 LIMIT 1', [clean]);
  return normalizePlanRow(res.rows[0] || null);
}

async function upsertPlan(data, adminId = null) {
  const code = String(data.code || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9_]/g, '_');
  const features = sanitizeFeatureList(data.features || []);
  const name = String(data.name || code).trim();
  const priceMonthly = Math.max(0, Number(data.price_monthly || 0));
  const description = String(data.description || '').trim();
  const sortOrder = Number(data.sort_order ?? 10);

  if (useMock()) {
    const { state } = getMock();
    const existing = state.plans.find((p) => p.code === code);
    if (existing) {
      existing.name = name;
      existing.price_monthly = priceMonthly;
      existing.description = description;
      existing.features = features;
      existing.sort_order = sortOrder;
      existing.updated_by = adminId;
      existing.updated_at = new Date().toISOString();
      return normalizePlanRow(existing);
    }
    const created = {
      code,
      name,
      price_monthly: priceMonthly,
      description,
      features,
      sort_order: sortOrder,
      is_active: true,
      updated_by: adminId,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.plans.push(created);
    return normalizePlanRow(created);
  }

  const res = await query(
    `INSERT INTO plans (code, name, price_monthly, description, features, sort_order, is_active, updated_by, updated_at)
     VALUES ($1,$2,$3,$4,$5::jsonb,$6,TRUE,$7,NOW())
     ON CONFLICT (code) DO UPDATE
       SET name = EXCLUDED.name,
           price_monthly = EXCLUDED.price_monthly,
           description = EXCLUDED.description,
           features = EXCLUDED.features,
           sort_order = EXCLUDED.sort_order,
           updated_by = EXCLUDED.updated_by,
           updated_at = NOW()
     RETURNING *`,
    [code, name, priceMonthly, description, JSON.stringify(features), sortOrder, adminId]
  );
  return normalizePlanRow(res.rows[0]);
}

async function buildPharmacyAccessInfo(pharmacy) {
  if (!pharmacy) {
    return {
      planCode: null,
      planName: null,
      planPrice: 0,
      planExpiresAt: null,
      planExpired: false,
      enabledFeatures: [],
    };
  }
  const planCode = String(pharmacy.plan_code || 'starter_99').toLowerCase();
  const plan =
    (await getPlanByCode(planCode)) ||
    normalizePlanRow(DEFAULT_PLANS.find((p) => p.code === planCode) || DEFAULT_PLANS[0]);
  const expiresAt = pharmacy.plan_expires_at || null;
  const planExpired = expiresAt ? new Date(expiresAt).getTime() < Date.now() : false;
  return {
    planCode: plan.code,
    planName: plan.name,
    planPrice: plan.price_monthly,
    planExpiresAt: expiresAt,
    planExpired,
    enabledFeatures: plan.features,
  };
}

async function updatePharmacyPlan(pharmacyId, { planCode, planExpiresAt }) {
  const cleanCode = String(planCode || 'starter_99').trim().toLowerCase();
  const expiryIso = planExpiresAt ? new Date(planExpiresAt).toISOString() : null;
  if (useMock()) {
    const p = getMock().state.pharmacies.find((x) => x.id === pharmacyId);
    if (!p) return null;
    p.plan_code = cleanCode;
    if (planExpiresAt !== undefined) p.plan_expires_at = expiryIso;
    p.updated_at = new Date().toISOString();
    return p;
  }
  const res = await query(
    `UPDATE pharmacies
        SET plan_code = $1,
            plan_expires_at = COALESCE($2, plan_expires_at),
            updated_at = NOW()
      WHERE id = $3
      RETURNING *`,
    [cleanCode, expiryIso, pharmacyId]
  );
  return res.rows[0] || null;
}

async function updatePharmacyTemplate(pharmacyId, templateId) {
  if (!VALID_TEMPLATE_IDS.has(templateId)) {
    const err = new Error('Invalid storefront template selected.');
    err.statusCode = 400;
    throw err;
  }
  if (useMock()) {
    const p = getMock().state.pharmacies.find((x) => x.id === pharmacyId);
    if (!p) return null;
    p.storefront_template = templateId;
    p.updated_at = new Date().toISOString();
    return p;
  }
  const res = await query(
    `UPDATE pharmacies
        SET storefront_template = $1,
            updated_at = NOW()
      WHERE id = $2
      RETURNING *`,
    [templateId, pharmacyId]
  );
  return res.rows[0] || null;
}

async function updatePharmacySlug(pharmacyId, newSlug, isPremiumSlug = false) {
  const cleanSlug = slugifyPharmacyName(newSlug);
  if (!cleanSlug || cleanSlug.length < 2) {
    const err = new Error('Please provide a valid subdomain slug (at least 2 characters).');
    err.statusCode = 400;
    throw err;
  }
  if (useMock()) {
    const { state } = getMock();
    const p = state.pharmacies.find((x) => x.id === pharmacyId);
    if (!p) return null;
    if (state.pharmacies.some((x) => x.id !== pharmacyId && x.slug === cleanSlug)) {
      const err = new Error(`Subdomain "${cleanSlug}" is already assigned to another pharmacy.`);
      err.statusCode = 409;
      throw err;
    }
    const oldSlug = p.slug;
    p.slug = cleanSlug;
    p.is_premium_slug = Boolean(isPremiumSlug);
    p.updated_at = new Date().toISOString();
    return { pharmacy: p, oldSlug };
  }

  const existing = await getPharmacyById(pharmacyId);
  if (!existing) return null;
  const dup = await query('SELECT 1 FROM pharmacies WHERE slug = $1 AND id <> $2 LIMIT 1', [
    cleanSlug,
    pharmacyId,
  ]);
  if (dup.rowCount > 0) {
    const err = new Error(`Subdomain "${cleanSlug}" is already assigned to another pharmacy.`);
    err.statusCode = 409;
    throw err;
  }
  const res = await query(
    `UPDATE pharmacies
        SET slug = $1,
            is_premium_slug = $2,
            updated_at = NOW()
      WHERE id = $3
      RETURNING *`,
    [cleanSlug, Boolean(isPremiumSlug), pharmacyId]
  );
  return { pharmacy: res.rows[0], oldSlug: existing.slug };
}

// ============================================================================
// PREMIUM SUBDOMAINS POOL (Admin-managed: Add / Delete anytime)
// ============================================================================
async function listPremiumSubdomains() {
  if (useMock()) {
    return [...getMock().state.premium_subdomains].sort(
      (a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime()
    );
  }
  const res = await query('SELECT * FROM premium_subdomains ORDER BY created_at DESC');
  return res.rows.map((r) => ({ ...r, price: Number(r.price || 0) }));
}

async function getPremiumSubdomainBySlug(slug) {
  const clean = slugifyPharmacyName(slug);
  if (!clean) return null;
  if (useMock()) {
    return getMock().state.premium_subdomains.find((d) => d.slug === clean && d.is_active !== false) || null;
  }
  const res = await query(
    'SELECT * FROM premium_subdomains WHERE slug = $1 AND is_active = TRUE LIMIT 1',
    [clean]
  );
  return res.rows[0] ? { ...res.rows[0], price: Number(res.rows[0].price || 0) } : null;
}

async function createPremiumSubdomain({ slug, price = 999, billing_cycle = 'YEARLY', notes = '' }, adminId = null) {
  const cleanSlug = slugifyPharmacyName(slug);
  if (!cleanSlug || cleanSlug.length < 2) {
    const err = new Error('Please enter a valid subdomain name (min 2 letters/digits).');
    err.statusCode = 400;
    throw err;
  }
  const safeCycle = ['MONTHLY', 'YEARLY', 'ONE_TIME'].includes(String(billing_cycle).toUpperCase())
    ? String(billing_cycle).toUpperCase()
    : 'YEARLY';
  const safePrice = Math.max(0, Number(price || 0));

  if (useMock()) {
    const { state, uuid } = getMock();
    if (state.premium_subdomains.some((d) => d.slug === cleanSlug)) {
      const err = new Error(`Premium domain "${cleanSlug}" already exists.`);
      err.statusCode = 409;
      throw err;
    }
    const row = {
      id: uuid(),
      slug: cleanSlug,
      price: safePrice,
      billing_cycle: safeCycle,
      notes: String(notes || '').trim() || null,
      is_active: true,
      created_by: adminId,
      created_at: new Date().toISOString(),
    };
    state.premium_subdomains.unshift(row);
    return row;
  }
  const res = await query(
    `INSERT INTO premium_subdomains (slug, price, billing_cycle, notes, is_active, created_by)
     VALUES ($1,$2,$3,$4,TRUE,$5)
     RETURNING *`,
    [cleanSlug, safePrice, safeCycle, String(notes || '').trim() || null, adminId]
  );
  return { ...res.rows[0], price: Number(res.rows[0].price || 0) };
}

async function deletePremiumSubdomain(id) {
  if (useMock()) {
    const { state } = getMock();
    const idx = state.premium_subdomains.findIndex((d) => d.id === id);
    if (idx === -1) return null;
    const [removed] = state.premium_subdomains.splice(idx, 1);
    return removed;
  }
  const res = await query('DELETE FROM premium_subdomains WHERE id = $1 RETURNING *', [id]);
  return res.rows[0] || null;
}

module.exports = {
  useMock,
  getMock,
  sanitizeUser,
  logAudit,
  listAuditLogs,
  listAuditLogsPaginated,
  findUserByLoginIdOrEmail,
  findUserById,
  findUserByFirebaseUid,
  markUserLogin,
  updateUserPassword,
  listAllUsers,
  listAllUsersPaginated,
  createPasswordResetRequest,
  consumePasswordResetToken,
  createPharmacyWithOwner,
  listPharmacies,
  listPharmaciesPaginated,
  getPharmacyById,
  getPharmacyBySlug,
  updatePharmacyProfile,
  setSubdomainStatus,
  saveDocumentRecord,
  getDocumentRecord,
  listPharmacyDocuments,
  recordWeeklyMedicineUpdate,
  getMonthlyComplianceMatrix,
  getPharmacyWeeklyHistory,
  listMedicines,
  createMedicine,
  updateMedicine,
  deleteMedicine,
  listBills,
  createBill,
  listInquiries,
  createInquiry,
  updateInquiry,
  listSubscriptions,
  createSubscription,
  purgeOldChatMessages,
  listChatConversations,
  listChatMessages,
  saveChatMessage,
  markChatRead,
  getSuperAdminDashboard,
  getExpiringMedicines,
  getCompletePlatformReport,
  createDoctor,
  listDoctorsFromBills,
  getOwnerDashboard,
  getNotificationPermissions,
  saveUserFcmToken,
  getPharmacyOwnerUser,
  createNotification,
  listPharmacyNotifications,
  markNotificationRead,
  getPharmacyFullDetails,
  listSuppliers,
  createSupplier,
  deleteSupplier,
  listStaff,
  createStaff,
  deleteStaff,
  listAttendance,
  getAttendanceSummary,
  markAttendance,
  listSalaries,
  upsertSalaryRecord,
  requestAccountDeletion,
  getIstDateString,
  listMedicinesWithAvailable,
  listDailySalesDates,
  listDailySalesEntries,
  createDailySalesBill,
  createDailySalesEntry,
  updateDailySalesEntry,
  deleteDailySalesEntry,
  deleteDailySalesBill,
  syncPendingDailySales,
  getLastSyncRun,
  listPlans,
  getPlanByCode,
  upsertPlan,
  buildPharmacyAccessInfo,
  updatePharmacyPlan,
  updatePharmacyTemplate,
  updatePharmacySlug,
  listPremiumSubdomains,
  getPremiumSubdomainBySlug,
  createPremiumSubdomain,
  deletePremiumSubdomain,
};
