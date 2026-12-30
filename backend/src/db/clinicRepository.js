const bcrypt = require('bcryptjs');
const env = require('../config/env');
const { query, withTransaction } = require('../config/neon');
const { slugifyPharmacyName } = require('../config/crypto');
const {
  DEFAULT_CLINIC_PLANS,
  DAY_NAMES,
  defaultTimingsForClinic,
  sanitizeClinicFeatureList,
} = require('../config/clinicFeatureRegistry');
const { useMock, getMock, sanitizeUser } = require('./repository');

function normalizePlan(row) {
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

function attachClinicUrl(c) {
  if (!c) return null;
  return {
    ...c,
    public_url: `https://${c.slug}.${env.appDomain}`,
  };
}

async function isSlugTakenAnywhere(slug, excludeClinicId = null) {
  const clean = slugifyPharmacyName(slug);
  if (!clean) return true;
  if (useMock()) {
    const { state } = getMock();
    if (state.pharmacies.some((p) => p.slug === clean)) return true;
    if (state.clinics.some((c) => c.slug === clean && c.id !== excludeClinicId)) return true;
    return false;
  }
  const pCheck = await query('SELECT 1 FROM pharmacies WHERE slug = $1 LIMIT 1', [clean]);
  if (pCheck.rowCount > 0) return true;
  const cCheck = excludeClinicId
    ? await query('SELECT 1 FROM clinics WHERE slug = $1 AND id <> $2 LIMIT 1', [clean, excludeClinicId])
    : await query('SELECT 1 FROM clinics WHERE slug = $1 LIMIT 1', [clean]);
  return cCheck.rowCount > 0;
}

// ============================================================================
// CLINIC PLANS (Separate from Pharmacy plans!)
// ============================================================================
async function listClinicPlans() {
  if (useMock()) {
    return [...getMock().state.clinic_plans]
      .sort((a, b) => Number(a.sort_order || 0) - Number(b.sort_order || 0))
      .map(normalizePlan);
  }
  const res = await query('SELECT * FROM clinic_plans ORDER BY sort_order ASC, price_monthly ASC');
  return res.rows.map(normalizePlan);
}

async function getClinicPlanByCode(code) {
  const clean = String(code || '').trim().toLowerCase();
  if (!clean) return null;
  if (useMock()) {
    const row = getMock().state.clinic_plans.find((p) => p.code.toLowerCase() === clean);
    return normalizePlan(row || null);
  }
  const res = await query('SELECT * FROM clinic_plans WHERE LOWER(code) = $1 LIMIT 1', [clean]);
  return normalizePlan(res.rows[0] || null);
}

async function upsertClinicPlan(data, adminId = null) {
  const code = String(data.code || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9_]/g, '_');
  const name = String(data.name || code).trim();
  const priceMonthly = Math.max(0, Number(data.price_monthly || 0));
  const description = String(data.description || '').trim();
  const features = sanitizeClinicFeatureList(data.features || []);
  const sortOrder = Number(data.sort_order ?? 10);

  if (useMock()) {
    const { state } = getMock();
    const existing = state.clinic_plans.find((p) => p.code === code);
    if (existing) {
      existing.name = name;
      existing.price_monthly = priceMonthly;
      existing.description = description;
      existing.features = features;
      existing.sort_order = sortOrder;
      existing.updated_by = adminId;
      existing.updated_at = new Date().toISOString();
      return normalizePlan(existing);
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
    state.clinic_plans.push(created);
    return normalizePlan(created);
  }

  const res = await query(
    `INSERT INTO clinic_plans (code, name, price_monthly, description, features, sort_order, is_active, updated_by, updated_at)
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
  return normalizePlan(res.rows[0]);
}

async function buildClinicAccessInfo(clinic) {
  if (!clinic) {
    return {
      planCode: null,
      planName: null,
      planPrice: 0,
      planExpiresAt: null,
      planExpired: false,
      enabledFeatures: [],
    };
  }
  const code = String(clinic.plan_code || 'clinic_basic').toLowerCase();
  const plan =
    (await getClinicPlanByCode(code)) ||
    normalizePlan(DEFAULT_CLINIC_PLANS.find((p) => p.code === code) || DEFAULT_CLINIC_PLANS[0]);
  const expiresAt = clinic.plan_expires_at || null;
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

// ============================================================================
// CLINICS CRUD
// ============================================================================
async function getClinicById(clinicId) {
  if (!clinicId) return null;
  if (useMock()) {
    return getMock().state.clinics.find((c) => c.id === clinicId) || null;
  }
  const res = await query('SELECT * FROM clinics WHERE id = $1 LIMIT 1', [clinicId]);
  return res.rows[0] || null;
}

async function getClinicBySlug(slug) {
  const clean = String(slug || '').trim().toLowerCase();
  if (!clean) return null;
  if (useMock()) {
    return getMock().state.clinics.find((c) => c.slug.toLowerCase() === clean) || null;
  }
  const res = await query('SELECT * FROM clinics WHERE LOWER(slug) = $1 LIMIT 1', [clean]);
  return res.rows[0] || null;
}

async function createClinicWithOwner({
  name,
  entityType = 'CLINIC',
  ownerName,
  contactNo,
  city,
  stateName,
  email,
  password,
  planCode = 'clinic_basic',
  planExpiresAt = null,
  customSlug = null,
  isPremiumSlug = false,
  createdBy = null,
}) {
  const passwordHash = await bcrypt.hash(password, 12);
  const normalizedEmail = String(email || '').trim().toLowerCase();
  const safeType = ['CLINIC', 'LAB', 'BOTH'].includes(String(entityType).toUpperCase())
    ? String(entityType).toUpperCase()
    : 'CLINIC';
  const cleanPlanCode = String(planCode || 'clinic_basic').trim().toLowerCase();
  const defaultExpiry = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString();
  const resolvedExpiry = planExpiresAt ? new Date(planExpiresAt).toISOString() : defaultExpiry;

  if (useMock()) {
    const { state, uuid, uniqueSlug } = getMock();
    if (
      state.users.some(
        (u) =>
          u.login_id.toLowerCase() === normalizedEmail ||
          (u.email && u.email.toLowerCase() === normalizedEmail)
      )
    ) {
      const err = new Error('An account with this email already exists.');
      err.statusCode = 409;
      throw err;
    }
    const desiredSlug = customSlug ? slugifyPharmacyName(customSlug) : null;
    if (desiredSlug && (await isSlugTakenAnywhere(desiredSlug))) {
      const err = new Error(`Subdomain "${desiredSlug}" is already taken.`);
      err.statusCode = 409;
      throw err;
    }
    const clinic = {
      id: uuid(),
      name: name.trim(),
      entity_type: safeType,
      slug: desiredSlug || uniqueSlug(name, city),
      owner_name: ownerName.trim(),
      contact_no: contactNo.trim(),
      email: normalizedEmail,
      address: null,
      city: city.trim(),
      state: stateName.trim(),
      pincode: null,
      registration_no: null,
      whatsapp_number: null,
      whatsapp_message: null,
      about: null,
      plan_code: cleanPlanCode,
      plan_expires_at: resolvedExpiry,
      is_premium_slug: Boolean(isPremiumSlug),
      profile_completed: false,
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
      firebase_uid: null,
      fcm_token: null,
      login_id: normalizedEmail,
      email: normalizedEmail,
      password_hash: passwordHash,
      full_name: ownerName.trim(),
      phone: contactNo.trim(),
      role: 'clinic_owner',
      pharmacy_id: null,
      clinic_id: clinic.id,
      must_change_password: false,
      password_change_deadline: null,
      password_changed_at: new Date().toISOString(),
      is_active: true,
      last_login_at: null,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.clinics.unshift(clinic);
    state.users.push(owner);
    // Default Sun–Sat timings
    for (const t of defaultTimingsForClinic()) {
      state.clinic_timings.push({ id: uuid(), clinic_id: clinic.id, ...t });
    }
    return { clinic: attachClinicUrl(clinic), owner: sanitizeUser(owner) };
  }

  return withTransaction(async (client) => {
    let slug = null;
    if (customSlug) {
      const cleaned = slugifyPharmacyName(customSlug);
      if (await isSlugTakenAnywhere(cleaned)) {
        const err = new Error(`Subdomain "${cleaned}" is already taken.`);
        err.statusCode = 409;
        throw err;
      }
      slug = cleaned;
    } else {
      const baseSlug = slugifyPharmacyName(name) || 'clinic';
      if (!(await isSlugTakenAnywhere(baseSlug))) {
        slug = baseSlug;
      } else {
        const citySlug = slugifyPharmacyName(city || '');
        const cityCandidate = citySlug ? `${baseSlug}-${citySlug}` : baseSlug;
        if (citySlug && !(await isSlugTakenAnywhere(cityCandidate))) {
          slug = cityCandidate;
        } else {
          let counter = 2;
          while (await isSlugTakenAnywhere(`${cityCandidate}-${counter}`)) {
            counter++;
          }
          slug = `${cityCandidate}-${counter}`;
        }
      }
    }

    const cRes = await client.query(
      `INSERT INTO clinics
         (name, entity_type, slug, owner_name, contact_no, email, city, state, plan_code, plan_expires_at, is_premium_slug, created_by)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
       RETURNING *`,
      [
        name.trim(),
        safeType,
        slug,
        ownerName.trim(),
        contactNo.trim(),
        normalizedEmail,
        city.trim(),
        stateName.trim(),
        cleanPlanCode,
        resolvedExpiry,
        Boolean(isPremiumSlug),
        createdBy,
      ]
    );
    const clinic = cRes.rows[0];

    const uRes = await client.query(
      `INSERT INTO users
         (login_id, email, password_hash, full_name, phone, role, pharmacy_id, clinic_id, must_change_password, is_active)
       VALUES ($1,$2,$3,$4,$5,'clinic_owner',NULL,$6,FALSE,TRUE)
       RETURNING *`,
      [normalizedEmail, normalizedEmail, passwordHash, ownerName.trim(), contactNo.trim(), clinic.id]
    );

    for (const t of defaultTimingsForClinic()) {
      await client.query(
        `INSERT INTO clinic_timings (clinic_id, day_of_week, is_open, open_time, close_time, break_start, break_end)
         VALUES ($1,$2,$3,$4,$5,$6,$7)
         ON CONFLICT (clinic_id, day_of_week) DO NOTHING`,
        [clinic.id, t.day_of_week, t.is_open, t.open_time, t.close_time, t.break_start, t.break_end]
      );
    }

    return { clinic: attachClinicUrl(clinic), owner: sanitizeUser(uRes.rows[0]) };
  });
}

async function listClinics() {
  if (useMock()) {
    const { state } = getMock();
    return state.clinics.map((c) => ({
      ...attachClinicUrl(c),
      service_count: state.clinic_services.filter((s) => s.clinic_id === c.id).length,
      booking_count: state.clinic_bookings.filter((b) => b.clinic_id === c.id).length,
    }));
  }
  const res = await query(
    `SELECT c.*,
            (SELECT COUNT(*)::int FROM clinic_services s WHERE s.clinic_id = c.id) AS service_count,
            (SELECT COUNT(*)::int FROM clinic_bookings b WHERE b.clinic_id = c.id) AS booking_count
       FROM clinics c
       ORDER BY c.created_at DESC`
  );
  return res.rows.map(attachClinicUrl);
}

async function updateClinicProfile(clinicId, data) {
  if (useMock()) {
    const c = getMock().state.clinics.find((x) => x.id === clinicId);
    if (!c) return null;
    if (data.name !== undefined) c.name = data.name;
    if (data.entity_type !== undefined) c.entity_type = data.entity_type;
    if (data.email !== undefined) c.email = data.email;
    if (data.contact_no !== undefined) c.contact_no = data.contact_no;
    if (data.address !== undefined) c.address = data.address;
    if (data.pincode !== undefined) c.pincode = data.pincode;
    if (data.city !== undefined) c.city = data.city;
    if (data.state !== undefined) c.state = data.state;
    if (data.registration_no !== undefined) c.registration_no = data.registration_no;
    if (data.whatsapp_number !== undefined) c.whatsapp_number = data.whatsapp_number || null;
    if (data.whatsapp_message !== undefined) c.whatsapp_message = data.whatsapp_message || null;
    if (data.about !== undefined) c.about = data.about || null;

    const ready = Boolean(c.email && c.registration_no && c.address);
    if (ready && !c.profile_completed) {
      c.profile_completed = true;
      if (c.subdomain_status === 'PENDING') c.subdomain_status = 'READY';
    }
    c.updated_at = new Date().toISOString();
    return attachClinicUrl(c);
  }
  const existing = await getClinicById(clinicId);
  if (!existing) return null;
  const merged = {
    name: data.name ?? existing.name,
    entity_type: data.entity_type ?? existing.entity_type,
    email: data.email ?? existing.email,
    contact_no: data.contact_no ?? existing.contact_no,
    address: data.address ?? existing.address,
    pincode: data.pincode ?? existing.pincode,
    city: data.city ?? existing.city,
    state: data.state ?? existing.state,
    registration_no: data.registration_no ?? existing.registration_no,
    whatsapp_number: data.whatsapp_number !== undefined ? data.whatsapp_number || null : existing.whatsapp_number,
    whatsapp_message: data.whatsapp_message !== undefined ? data.whatsapp_message || null : existing.whatsapp_message,
    about: data.about !== undefined ? data.about || null : existing.about,
  };
  const ready = Boolean(merged.email && merged.registration_no && merged.address);
  const nextStatus = ready && existing.subdomain_status === 'PENDING' ? 'READY' : existing.subdomain_status;

  const res = await query(
    `UPDATE clinics
        SET name = $1, entity_type = $2, email = $3, contact_no = $4,
            address = $5, pincode = $6, city = $7, state = $8,
            registration_no = $9, whatsapp_number = $10, whatsapp_message = $11,
            about = $12, profile_completed = $13, subdomain_status = $14, updated_at = NOW()
      WHERE id = $15
      RETURNING *`,
    [
      merged.name, merged.entity_type, merged.email, merged.contact_no,
      merged.address, merged.pincode, merged.city, merged.state,
      merged.registration_no, merged.whatsapp_number, merged.whatsapp_message,
      merged.about, ready || existing.profile_completed, nextStatus, clinicId,
    ]
  );
  return attachClinicUrl(res.rows[0]);
}

async function setClinicSubdomainStatus(clinicId, status, adminId) {
  if (useMock()) {
    const c = getMock().state.clinics.find((x) => x.id === clinicId);
    if (!c) return null;
    c.subdomain_status = status;
    if (status === 'ACTIVE') {
      c.subdomain_released_at = new Date().toISOString();
      c.subdomain_released_by = adminId;
    }
    c.updated_at = new Date().toISOString();
    return attachClinicUrl(c);
  }
  const res = await query(
    `UPDATE clinics
        SET subdomain_status = $1,
            subdomain_released_at = CASE WHEN $1 = 'ACTIVE' THEN NOW() ELSE subdomain_released_at END,
            subdomain_released_by = CASE WHEN $1 = 'ACTIVE' THEN $2 ELSE subdomain_released_by END,
            updated_at = NOW()
      WHERE id = $3
      RETURNING *`,
    [status, adminId, clinicId]
  );
  return attachClinicUrl(res.rows[0] || null);
}

async function updateClinicPlan(clinicId, { planCode, planExpiresAt }) {
  const cleanCode = String(planCode || 'clinic_basic').trim().toLowerCase();
  const expiryIso = planExpiresAt ? new Date(planExpiresAt).toISOString() : null;
  if (useMock()) {
    const c = getMock().state.clinics.find((x) => x.id === clinicId);
    if (!c) return null;
    c.plan_code = cleanCode;
    if (planExpiresAt !== undefined) c.plan_expires_at = expiryIso;
    c.updated_at = new Date().toISOString();
    return attachClinicUrl(c);
  }
  const res = await query(
    `UPDATE clinics
        SET plan_code = $1,
            plan_expires_at = COALESCE($2, plan_expires_at),
            updated_at = NOW()
      WHERE id = $3
      RETURNING *`,
    [cleanCode, expiryIso, clinicId]
  );
  return attachClinicUrl(res.rows[0] || null);
}

async function updateClinicSlug(clinicId, newSlug, isPremiumSlug = false) {
  const cleanSlug = slugifyPharmacyName(newSlug);
  if (!cleanSlug || cleanSlug.length < 2) {
    const err = new Error('Please enter a valid subdomain slug.');
    err.statusCode = 400;
    throw err;
  }
  if (await isSlugTakenAnywhere(cleanSlug, clinicId)) {
    const err = new Error(`Subdomain "${cleanSlug}" is already taken by another pharmacy or clinic.`);
    err.statusCode = 409;
    throw err;
  }
  if (useMock()) {
    const c = getMock().state.clinics.find((x) => x.id === clinicId);
    if (!c) return null;
    const oldSlug = c.slug;
    c.slug = cleanSlug;
    c.is_premium_slug = Boolean(isPremiumSlug);
    c.updated_at = new Date().toISOString();
    return { clinic: attachClinicUrl(c), oldSlug };
  }
  const existing = await getClinicById(clinicId);
  if (!existing) return null;
  const res = await query(
    'UPDATE clinics SET slug = $1, is_premium_slug = $2, updated_at = NOW() WHERE id = $3 RETURNING *',
    [cleanSlug, Boolean(isPremiumSlug), clinicId]
  );
  return { clinic: attachClinicUrl(res.rows[0]), oldSlug: existing.slug };
}

// ============================================================================
// SERVICES LISTING WITH PRICE
// ============================================================================
async function listClinicServices(clinicId, { publicOnly = false } = {}) {
  if (useMock()) {
    return getMock().state.clinic_services
      .filter((s) => s.clinic_id === clinicId && (!publicOnly || s.is_available !== false))
      .sort((a, b) => a.category.localeCompare(b.category) || a.name.localeCompare(b.name));
  }
  const extra = publicOnly ? 'AND is_available = TRUE' : '';
  const res = await query(
    `SELECT * FROM clinic_services WHERE clinic_id = $1 ${extra} ORDER BY category ASC, name ASC`,
    [clinicId]
  );
  return res.rows.map((r) => ({ ...r, price: Number(r.price || 0) }));
}

async function createClinicService(clinicId, data) {
  if (useMock()) {
    const { state, uuid } = getMock();
    const row = {
      id: uuid(),
      clinic_id: clinicId,
      name: data.name.trim(),
      category: data.category || 'Consultation',
      price: Number(data.price || 0),
      duration_mins: Number(data.duration_mins || 20),
      description: data.description || '',
      is_available: data.is_available !== false,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.clinic_services.push(row);
    return row;
  }
  const res = await query(
    `INSERT INTO clinic_services (clinic_id, name, category, price, duration_mins, description, is_available)
     VALUES ($1,$2,$3,$4,$5,$6,$7)
     RETURNING *`,
    [
      clinicId, data.name.trim(), data.category || 'Consultation', Number(data.price || 0),
      Number(data.duration_mins || 20), data.description || '', data.is_available !== false,
    ]
  );
  return { ...res.rows[0], price: Number(res.rows[0].price || 0) };
}

async function updateClinicService(clinicId, serviceId, data) {
  if (useMock()) {
    const row = getMock().state.clinic_services.find((s) => s.id === serviceId && s.clinic_id === clinicId);
    if (!row) return null;
    if (data.name !== undefined) row.name = data.name.trim();
    if (data.category !== undefined) row.category = data.category;
    if (data.price !== undefined) row.price = Number(data.price);
    if (data.duration_mins !== undefined) row.duration_mins = Number(data.duration_mins);
    if (data.description !== undefined) row.description = data.description;
    if (data.is_available !== undefined) row.is_available = Boolean(data.is_available);
    row.updated_at = new Date().toISOString();
    return row;
  }
  const curRes = await query('SELECT * FROM clinic_services WHERE id = $1 AND clinic_id = $2 LIMIT 1', [serviceId, clinicId]);
  const cur = curRes.rows[0];
  if (!cur) return null;
  const res = await query(
    `UPDATE clinic_services
        SET name = $1, category = $2, price = $3, duration_mins = $4,
            description = $5, is_available = $6, updated_at = NOW()
      WHERE id = $7 AND clinic_id = $8
      RETURNING *`,
    [
      data.name ?? cur.name, data.category ?? cur.category,
      data.price !== undefined ? Number(data.price) : cur.price,
      data.duration_mins !== undefined ? Number(data.duration_mins) : cur.duration_mins,
      data.description ?? cur.description,
      data.is_available !== undefined ? Boolean(data.is_available) : cur.is_available,
      serviceId, clinicId,
    ]
  );
  return { ...res.rows[0], price: Number(res.rows[0].price || 0) };
}

async function deleteClinicService(clinicId, serviceId) {
  if (useMock()) {
    const { state } = getMock();
    const idx = state.clinic_services.findIndex((s) => s.id === serviceId && s.clinic_id === clinicId);
    if (idx === -1) return null;
    const [removed] = state.clinic_services.splice(idx, 1);
    return removed;
  }
  const res = await query('DELETE FROM clinic_services WHERE id = $1 AND clinic_id = $2 RETURNING *', [serviceId, clinicId]);
  return res.rows[0] || null;
}

// ============================================================================
// CLINIC STAFF & DOCTORS
// ============================================================================
async function listClinicStaff(clinicId) {
  if (useMock()) {
    return getMock().state.clinic_staff.filter((s) => s.clinic_id === clinicId);
  }
  const res = await query('SELECT * FROM clinic_staff WHERE clinic_id = $1 ORDER BY created_at DESC', [clinicId]);
  return res.rows.map((r) => ({ ...r, monthly_salary: Number(r.monthly_salary || 0) }));
}

async function createClinicStaff(clinicId, data) {
  if (useMock()) {
    const { state, uuid } = getMock();
    const row = {
      id: uuid(),
      clinic_id: clinicId,
      name: data.name.trim(),
      role_title: data.role_title || 'Staff',
      qualification: data.qualification || '',
      phone: data.phone.trim(),
      monthly_salary: Number(data.monthly_salary || 0),
      is_active: true,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.clinic_staff.unshift(row);
    return row;
  }
  const res = await query(
    `INSERT INTO clinic_staff (clinic_id, name, role_title, qualification, phone, monthly_salary)
     VALUES ($1,$2,$3,$4,$5,$6)
     RETURNING *`,
    [clinicId, data.name.trim(), data.role_title || 'Staff', data.qualification || '', data.phone.trim(), Number(data.monthly_salary || 0)]
  );
  return { ...res.rows[0], monthly_salary: Number(res.rows[0].monthly_salary || 0) };
}

async function updateClinicStaff(clinicId, staffId, data) {
  if (useMock()) {
    const row = getMock().state.clinic_staff.find((s) => s.id === staffId && s.clinic_id === clinicId);
    if (!row) return null;
    if (data.name !== undefined) row.name = data.name.trim();
    if (data.role_title !== undefined) row.role_title = data.role_title;
    if (data.qualification !== undefined) row.qualification = data.qualification;
    if (data.phone !== undefined) row.phone = data.phone.trim();
    if (data.monthly_salary !== undefined) row.monthly_salary = Number(data.monthly_salary);
    row.updated_at = new Date().toISOString();
    return row;
  }
  const curRes = await query('SELECT * FROM clinic_staff WHERE id = $1 AND clinic_id = $2 LIMIT 1', [staffId, clinicId]);
  const cur = curRes.rows[0];
  if (!cur) return null;
  const res = await query(
    `UPDATE clinic_staff
        SET name = $1, role_title = $2, qualification = $3, phone = $4, monthly_salary = $5, updated_at = NOW()
      WHERE id = $6 AND clinic_id = $7
      RETURNING *`,
    [
      data.name ?? cur.name, data.role_title ?? cur.role_title,
      data.qualification ?? cur.qualification, data.phone ?? cur.phone,
      data.monthly_salary !== undefined ? Number(data.monthly_salary) : cur.monthly_salary,
      staffId, clinicId,
    ]
  );
  return { ...res.rows[0], monthly_salary: Number(res.rows[0].monthly_salary || 0) };
}

async function deleteClinicStaff(clinicId, staffId) {
  if (useMock()) {
    const { state } = getMock();
    const idx = state.clinic_staff.findIndex((s) => s.id === staffId && s.clinic_id === clinicId);
    if (idx === -1) return null;
    const [removed] = state.clinic_staff.splice(idx, 1);
    return removed;
  }
  const res = await query('DELETE FROM clinic_staff WHERE id = $1 AND clinic_id = $2 RETURNING *', [staffId, clinicId]);
  return res.rows[0] || null;
}

// ============================================================================
// WEEKLY TIMINGS (Sunday = 0 to Saturday = 6)
// ============================================================================
async function getClinicTimings(clinicId) {
  if (useMock()) {
    const { state, uuid } = getMock();
    let rows = state.clinic_timings.filter((t) => t.clinic_id === clinicId);
    if (rows.length < 7) {
      for (const def of defaultTimingsForClinic()) {
        if (!rows.some((r) => r.day_of_week === def.day_of_week)) {
          const item = { id: uuid(), clinic_id: clinicId, ...def };
          state.clinic_timings.push(item);
          rows.push(item);
        }
      }
    }
    return rows
      .sort((a, b) => a.day_of_week - b.day_of_week)
      .map((r) => ({ ...r, day_name: DAY_NAMES[r.day_of_week] }));
  }
  const res = await query(
    'SELECT * FROM clinic_timings WHERE clinic_id = $1 ORDER BY day_of_week ASC',
    [clinicId]
  );
  if (res.rows.length < 7) {
    for (const def of defaultTimingsForClinic()) {
      await query(
        `INSERT INTO clinic_timings (clinic_id, day_of_week, is_open, open_time, close_time, break_start, break_end)
         VALUES ($1,$2,$3,$4,$5,$6,$7)
         ON CONFLICT (clinic_id, day_of_week) DO NOTHING`,
        [clinicId, def.day_of_week, def.is_open, def.open_time, def.close_time, def.break_start, def.break_end]
      );
    }
    const fresh = await query(
      'SELECT * FROM clinic_timings WHERE clinic_id = $1 ORDER BY day_of_week ASC',
      [clinicId]
    );
    return fresh.rows.map((r) => ({ ...r, day_name: DAY_NAMES[r.day_of_week] }));
  }
  return res.rows.map((r) => ({ ...r, day_name: DAY_NAMES[r.day_of_week] }));
}

async function saveClinicTimings(clinicId, timingsArray) {
  if (useMock()) {
    const { state, uuid } = getMock();
    for (const t of timingsArray) {
      const dow = Number(t.day_of_week);
      if (dow < 0 || dow > 6) continue;
      let existing = state.clinic_timings.find((x) => x.clinic_id === clinicId && x.day_of_week === dow);
      if (!existing) {
        existing = { id: uuid(), clinic_id: clinicId, day_of_week: dow };
        state.clinic_timings.push(existing);
      }
      existing.day_name = DAY_NAMES[dow];
      existing.is_open = Boolean(t.is_open);
      existing.open_time = String(t.open_time || '09:00');
      existing.close_time = String(t.close_time || '20:00');
      existing.break_start = t.break_start || null;
      existing.break_end = t.break_end || null;
    }
    return getClinicTimings(clinicId);
  }
  for (const t of timingsArray) {
    const dow = Number(t.day_of_week);
    if (dow < 0 || dow > 6) continue;
    await query(
      `INSERT INTO clinic_timings (clinic_id, day_of_week, is_open, open_time, close_time, break_start, break_end)
       VALUES ($1,$2,$3,$4,$5,$6,$7)
       ON CONFLICT (clinic_id, day_of_week) DO UPDATE
         SET is_open = EXCLUDED.is_open,
             open_time = EXCLUDED.open_time,
             close_time = EXCLUDED.close_time,
             break_start = EXCLUDED.break_start,
             break_end = EXCLUDED.break_end`,
      [
        clinicId, dow, Boolean(t.is_open), String(t.open_time || '09:00'),
        String(t.close_time || '20:00'), t.break_start || null, t.break_end || null,
      ]
    );
  }
  return getClinicTimings(clinicId);
}

// ============================================================================
// ONLINE BOOKINGS (From public /c/:slug subdomain)
// ============================================================================
async function listClinicBookings(clinicId) {
  if (useMock()) {
    return [...getMock().state.clinic_bookings]
      .filter((b) => b.clinic_id === clinicId)
      .sort((a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime());
  }
  const res = await query(
    'SELECT * FROM clinic_bookings WHERE clinic_id = $1 ORDER BY created_at DESC LIMIT 200',
    [clinicId]
  );
  return res.rows.map((r) => ({ ...r, service_price_snapshot: Number(r.service_price_snapshot || 0) }));
}

async function createClinicBooking(clinicId, data) {
  const services = await listClinicServices(clinicId);
  const service = data.service_id ? services.find((s) => s.id === data.service_id) : null;
  const bookingNo = `BK-${Date.now().toString().slice(-6)}`;
  const svcName = service?.name || data.service_name || 'General Consultation';
  const svcPrice = service ? Number(service.price || 0) : Number(data.service_price || 0);

  if (useMock()) {
    const { state, uuid } = getMock();
    const row = {
      id: uuid(),
      clinic_id: clinicId,
      booking_no: bookingNo,
      service_id: service?.id || null,
      service_name_snapshot: svcName,
      service_price_snapshot: svcPrice,
      patient_name: data.patient_name.trim(),
      patient_phone: data.patient_phone.trim(),
      booking_date: data.booking_date,
      booking_slot: data.booking_slot || 'Morning',
      notes: data.notes || null,
      status: 'PENDING',
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.clinic_bookings.unshift(row);
    return row;
  }
  const res = await query(
    `INSERT INTO clinic_bookings
       (clinic_id, booking_no, service_id, service_name_snapshot, service_price_snapshot, patient_name, patient_phone, booking_date, booking_slot, notes, status)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,'PENDING')
     RETURNING *`,
    [
      clinicId, bookingNo, service?.id || null, svcName, svcPrice,
      data.patient_name.trim(), data.patient_phone.trim(),
      data.booking_date, data.booking_slot || 'Morning', data.notes || null,
    ]
  );
  return { ...res.rows[0], service_price_snapshot: Number(res.rows[0].service_price_snapshot || 0) };
}

async function updateClinicBookingStatus(clinicId, bookingId, status) {
  const safeStatus = ['PENDING', 'CONFIRMED', 'COMPLETED', 'CANCELLED'].includes(String(status).toUpperCase())
    ? String(status).toUpperCase()
    : 'PENDING';
  if (useMock()) {
    const row = getMock().state.clinic_bookings.find((b) => b.id === bookingId && b.clinic_id === clinicId);
    if (!row) return null;
    row.status = safeStatus;
    row.updated_at = new Date().toISOString();
    return row;
  }
  const res = await query(
    'UPDATE clinic_bookings SET status = $1, updated_at = NOW() WHERE id = $2 AND clinic_id = $3 RETURNING *',
    [safeStatus, bookingId, clinicId]
  );
  return res.rows[0] || null;
}

// ============================================================================
// MANUAL PAYMENT RECORDS (Add & Edit)
// ============================================================================
async function listClinicPayments(clinicId) {
  if (useMock()) {
    return [...getMock().state.clinic_payments]
      .filter((p) => p.clinic_id === clinicId)
      .sort((a, b) => new Date(b.payment_date || b.created_at).getTime() - new Date(a.payment_date || a.created_at).getTime());
  }
  const res = await query(
    'SELECT * FROM clinic_payments WHERE clinic_id = $1 ORDER BY payment_date DESC, created_at DESC LIMIT 300',
    [clinicId]
  );
  return res.rows.map((r) => ({ ...r, amount: Number(r.amount || 0) }));
}

async function createClinicPayment(clinicId, data, actorId = null) {
  const payDate = data.payment_date || new Date().toISOString().slice(0, 10);
  if (useMock()) {
    const { state, uuid } = getMock();
    const row = {
      id: uuid(),
      clinic_id: clinicId,
      booking_id: data.booking_id || null,
      patient_name: data.patient_name.trim(),
      service_name: data.service_name || '',
      amount: Number(data.amount || 0),
      payment_mode: data.payment_mode || 'CASH',
      status: data.status || 'PAID',
      payment_date: payDate,
      reference_no: data.reference_no || null,
      notes: data.notes || null,
      recorded_by: actorId,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.clinic_payments.unshift(row);
    return row;
  }
  const res = await query(
    `INSERT INTO clinic_payments
       (clinic_id, booking_id, patient_name, service_name, amount, payment_mode, status, payment_date, reference_no, notes, recorded_by)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)
     RETURNING *`,
    [
      clinicId, data.booking_id || null, data.patient_name.trim(), data.service_name || '',
      Number(data.amount || 0), data.payment_mode || 'CASH', data.status || 'PAID',
      payDate, data.reference_no || null, data.notes || null, actorId,
    ]
  );
  return { ...res.rows[0], amount: Number(res.rows[0].amount || 0) };
}

async function updateClinicPayment(clinicId, paymentId, data) {
  if (useMock()) {
    const row = getMock().state.clinic_payments.find((p) => p.id === paymentId && p.clinic_id === clinicId);
    if (!row) return null;
    if (data.patient_name !== undefined) row.patient_name = data.patient_name.trim();
    if (data.service_name !== undefined) row.service_name = data.service_name;
    if (data.amount !== undefined) row.amount = Number(data.amount);
    if (data.payment_mode !== undefined) row.payment_mode = data.payment_mode;
    if (data.status !== undefined) row.status = data.status;
    if (data.payment_date !== undefined) row.payment_date = data.payment_date;
    if (data.reference_no !== undefined) row.reference_no = data.reference_no || null;
    if (data.notes !== undefined) row.notes = data.notes || null;
    row.updated_at = new Date().toISOString();
    return row;
  }
  const curRes = await query('SELECT * FROM clinic_payments WHERE id = $1 AND clinic_id = $2 LIMIT 1', [paymentId, clinicId]);
  const cur = curRes.rows[0];
  if (!cur) return null;
  const res = await query(
    `UPDATE clinic_payments
        SET patient_name = $1, service_name = $2, amount = $3, payment_mode = $4,
            status = $5, payment_date = $6, reference_no = $7, notes = $8, updated_at = NOW()
      WHERE id = $9 AND clinic_id = $10
      RETURNING *`,
    [
      data.patient_name ?? cur.patient_name, data.service_name ?? cur.service_name,
      data.amount !== undefined ? Number(data.amount) : cur.amount,
      data.payment_mode ?? cur.payment_mode, data.status ?? cur.status,
      data.payment_date ?? cur.payment_date,
      data.reference_no !== undefined ? data.reference_no || null : cur.reference_no,
      data.notes !== undefined ? data.notes || null : cur.notes,
      paymentId, clinicId,
    ]
  );
  return { ...res.rows[0], amount: Number(res.rows[0].amount || 0) };
}

async function deleteClinicPayment(clinicId, paymentId) {
  if (useMock()) {
    const { state } = getMock();
    const idx = state.clinic_payments.findIndex((p) => p.id === paymentId && p.clinic_id === clinicId);
    if (idx === -1) return null;
    const [removed] = state.clinic_payments.splice(idx, 1);
    return removed;
  }
  const res = await query('DELETE FROM clinic_payments WHERE id = $1 AND clinic_id = $2 RETURNING *', [paymentId, clinicId]);
  return res.rows[0] || null;
}

// ============================================================================
// CLINIC INQUIRIES & SUBSCRIPTIONS (Strictly separate from Pharmacy!)
// ============================================================================
async function listClinicInquiries() {
  if (useMock()) {
    return [...getMock().state.clinic_inquiries].sort(
      (a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime()
    );
  }
  const res = await query('SELECT * FROM clinic_inquiries ORDER BY created_at DESC');
  return res.rows;
}

async function createClinicInquiry(data) {
  const safeType = ['CLINIC', 'LAB', 'BOTH'].includes(String(data.entity_type || 'CLINIC').toUpperCase())
    ? String(data.entity_type || 'CLINIC').toUpperCase()
    : 'CLINIC';
  if (useMock()) {
    const { state, uuid } = getMock();
    const row = {
      id: uuid(),
      clinic_name: data.clinic_name.trim(),
      entity_type: safeType,
      owner_name: data.owner_name.trim(),
      contact_no: data.contact_no.trim(),
      email: data.email || null,
      city: data.city.trim(),
      state: data.state.trim(),
      plan_name: data.plan_name || null,
      billing_cycle: data.billing_cycle || null,
      plan_price: data.plan_price || null,
      message: data.message || null,
      status: 'NEW',
      admin_notes: null,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.clinic_inquiries.unshift(row);
    return row;
  }
  const res = await query(
    `INSERT INTO clinic_inquiries
       (clinic_name, entity_type, owner_name, contact_no, email, city, state, plan_name, billing_cycle, plan_price, message)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)
     RETURNING *`,
    [
      data.clinic_name.trim(), safeType, data.owner_name.trim(), data.contact_no.trim(),
      data.email || null, data.city.trim(), data.state.trim(),
      data.plan_name || null, data.billing_cycle || null, data.plan_price || null, data.message || null,
    ]
  );
  return res.rows[0];
}

async function updateClinicInquiry(id, { status, admin_notes }) {
  if (useMock()) {
    const row = getMock().state.clinic_inquiries.find((i) => i.id === id);
    if (!row) return null;
    if (status) row.status = status;
    if (admin_notes !== undefined) row.admin_notes = admin_notes;
    row.updated_at = new Date().toISOString();
    return row;
  }
  const res = await query(
    `UPDATE clinic_inquiries
        SET status = COALESCE($1, status),
            admin_notes = COALESCE($2, admin_notes),
            updated_at = NOW()
      WHERE id = $3
      RETURNING *`,
    [status || null, admin_notes !== undefined ? admin_notes : null, id]
  );
  return res.rows[0] || null;
}

async function listClinicSubscriptions(clinicId = null) {
  if (useMock()) {
    const { state } = getMock();
    return state.clinic_subscriptions
      .filter((s) => !clinicId || s.clinic_id === clinicId)
      .map((s) => ({
        ...s,
        clinic_name: state.clinics.find((c) => c.id === s.clinic_id)?.name || s.clinic_name,
      }));
  }
  const params = [];
  let where = '';
  if (clinicId) {
    params.push(clinicId);
    where = 'WHERE s.clinic_id = $1';
  }
  const res = await query(
    `SELECT s.*, c.name AS clinic_name, c.slug AS clinic_slug, c.entity_type
       FROM clinic_subscriptions s
       JOIN clinics c ON c.id = s.clinic_id
       ${where}
       ORDER BY s.billing_month DESC, s.created_at DESC`,
    params
  );
  return res.rows.map((r) => ({ ...r, amount: Number(r.amount || 0) }));
}

async function createClinicSubscription(data, adminId) {
  if (useMock()) {
    const { state, uuid } = getMock();
    const clinic = state.clinics.find((c) => c.id === data.clinic_id);
    if (!clinic) return null;
    const row = {
      id: uuid(),
      clinic_id: data.clinic_id,
      clinic_name: clinic.name,
      plan_code: data.plan_code || clinic.plan_code || 'clinic_basic',
      plan_name: data.plan_name || 'Clinic Basic',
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
    state.clinic_subscriptions.unshift(row);
    return row;
  }
  const res = await query(
    `INSERT INTO clinic_subscriptions
       (clinic_id, plan_code, plan_name, billing_month, amount, currency, status, payment_mode, reference_no, paid_at, notes, recorded_by)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9, CASE WHEN $7 = 'PAID' THEN NOW() ELSE NULL END, $10, $11)
     RETURNING *`,
    [
      data.clinic_id, data.plan_code || 'clinic_basic', data.plan_name || 'Clinic Basic',
      data.billing_month, Number(data.amount), data.currency || 'INR',
      data.status || 'PAID', data.payment_mode || 'UPI',
      data.reference_no || null, data.notes || null, adminId,
    ]
  );
  return { ...res.rows[0], amount: Number(res.rows[0].amount || 0) };
}

async function getClinicDashboard(clinicId) {
  const [clinic, services, staff, bookings, payments] = await Promise.all([
    getClinicById(clinicId),
    listClinicServices(clinicId),
    listClinicStaff(clinicId),
    listClinicBookings(clinicId),
    listClinicPayments(clinicId),
  ]);
  const today = new Date().toISOString().slice(0, 10);
  const todayBookings = bookings.filter((b) => String(b.booking_date).slice(0, 10) === today).length;
  const pendingBookings = bookings.filter((b) => b.status === 'PENDING').length;
  const totalCollected = payments
    .filter((p) => p.status === 'PAID')
    .reduce((sum, p) => sum + Number(p.amount || 0), 0);
  const pendingPayments = payments
    .filter((p) => p.status === 'PENDING')
    .reduce((sum, p) => sum + Number(p.amount || 0), 0);

  // Service category distribution for Dashboard Donut Circle Chart
  const distMap = new Map();
  for (const s of services) {
    const cat = String(s.category || 'Other').trim() || 'Other';
    distMap.set(cat, (distMap.get(cat) || 0) + 1);
  }
  const serviceDistribution = Array.from(distMap.entries())
    .map(([category, count]) => ({
      category,
      count,
      percent: services.length ? Math.round((count / services.length) * 100) : 0,
    }))
    .sort((a, b) => b.count - a.count);

  return {
    clinic: attachClinicUrl(clinic),
    stats: {
      totalServices: services.length,
      availableServices: services.filter((s) => s.is_available !== false).length,
      totalStaff: staff.length,
      totalBookings: bookings.length,
      todayBookings,
      pendingBookings,
      totalCollected,
      pendingPayments,
    },
    serviceDistribution,
    recentBookings: bookings.slice(0, 6),
    recentPayments: payments.slice(0, 6),
  };
}

module.exports = {
  isSlugTakenAnywhere,
  listClinicPlans,
  getClinicPlanByCode,
  upsertClinicPlan,
  buildClinicAccessInfo,
  getClinicById,
  getClinicBySlug,
  createClinicWithOwner,
  listClinics,
  updateClinicProfile,
  setClinicSubdomainStatus,
  updateClinicPlan,
  updateClinicSlug,
  listClinicServices,
  createClinicService,
  updateClinicService,
  deleteClinicService,
  listClinicStaff,
  createClinicStaff,
  updateClinicStaff,
  deleteClinicStaff,
  getClinicTimings,
  saveClinicTimings,
  listClinicBookings,
  createClinicBooking,
  updateClinicBookingStatus,
  listClinicPayments,
  createClinicPayment,
  updateClinicPayment,
  deleteClinicPayment,
  listClinicInquiries,
  createClinicInquiry,
  updateClinicInquiry,
  listClinicSubscriptions,
  createClinicSubscription,
  getClinicDashboard,
};
