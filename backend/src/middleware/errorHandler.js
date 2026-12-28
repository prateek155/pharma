function errorHandler(err, _req, res, _next) {
  const status = err.statusCode || err.status || 500;
  if (status >= 500) {
    console.error('[API Error]', err);
  }
  res.status(status).json({
    error: status >= 500 ? 'Internal server error.' : err.message || 'Request failed.',
    ...(err.details ? { details: err.details } : {}),
  });
}

function notFoundHandler(_req, res) {
  res.status(404).json({ error: 'Endpoint not found.' });
}

module.exports = { errorHandler, notFoundHandler };
