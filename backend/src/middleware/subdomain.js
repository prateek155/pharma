const env = require('../config/env');

const RESERVED_SUBDOMAINS = new Set(['www', 'api', 'admin', 'owner', 'app', 'mail', 'static']);

/**
 * Extracts pharmacy slug from Host header when accessed via wildcard subdomain:
 * e.g., `gupta-pharmacy.pharmahub.in` -> `gupta-pharmacy`.
 */
function resolveSubdomain(req, _res, next) {
  const hostHeader = String(req.headers['x-forwarded-host'] || req.headers.host || '')
    .split(':')[0]
    .toLowerCase()
    .trim();

  req.pharmacySubdomainSlug = null;

  const baseDomain = env.appDomain.toLowerCase();
  if (hostHeader.endsWith(`.${baseDomain}`)) {
    const candidate = hostHeader.slice(0, -(baseDomain.length + 1));
    if (candidate && !candidate.includes('.') && !RESERVED_SUBDOMAINS.has(candidate)) {
      req.pharmacySubdomainSlug = candidate;
    }
  } else if (hostHeader.endsWith('.localhost')) {
    const candidate = hostHeader.slice(0, -'.localhost'.length);
    if (candidate && !candidate.includes('.') && !RESERVED_SUBDOMAINS.has(candidate)) {
      req.pharmacySubdomainSlug = candidate;
    }
  }
  next();
}

module.exports = { resolveSubdomain };
