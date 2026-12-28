const env = require('../config/env');

let transporter = null;

function getTransporter() {
  if (!env.smtp.host || !env.smtp.user || !env.smtp.pass) {
    return null;
  }
  if (!transporter) {
    const nodemailer = require('nodemailer');
    transporter = nodemailer.createTransport({
      host: env.smtp.host,
      port: env.smtp.port,
      secure: env.smtp.secure,
      auth: {
        user: env.smtp.user,
        pass: env.smtp.pass,
      },
    });
  }
  return transporter;
}

async function sendPasswordResetEmail({ to, name, rawToken, expiresAt }) {
  if (!to) {
    return { sent: false, mode: 'missing_email' };
  }
  const client = getTransporter();
  if (!client) {
    console.warn(`[Email] SMTP not configured. Skipping email delivery to ${to}.`);
    return { sent: false, mode: 'smtp_not_configured' };
  }

  const expLabel = new Date(expiresAt).toLocaleString('en-IN', {
    timeZone: 'Asia/Kolkata',
    dateStyle: 'medium',
    timeStyle: 'short',
  });

  const html = `
    <div style="font-family:Arial,sans-serif;max-width:520px;margin:auto;padding:24px;border:1px solid #e2e8f0;border-radius:14px;">
      <h2 style="color:#1e3a8a;margin:0 0 8px;">PharmaHub Password Reset</h2>
      <p style="color:#334155;font-size:14px;">Hello ${name || 'User'},</p>
      <p style="color:#334155;font-size:14px;">
        We received a request to reset your PharmaHub account password. Use the one-time reset token below before <b>${expLabel} IST</b>:
      </p>
      <div style="background:#eff6ff;border:1px solid #bfdbfe;border-radius:10px;padding:14px;text-align:center;margin:18px 0;">
        <code style="font-size:16px;font-weight:700;letter-spacing:1px;color:#1d4ed8;">${rawToken}</code>
      </div>
      <p style="color:#64748b;font-size:12px;">
        If you did not request this password reset, you can safely ignore this email.
      </p>
    </div>
  `;

  const info = await client.sendMail({
    from: env.smtp.from,
    to,
    subject: 'PharmaHub Password Reset Token',
    text: `Hello ${name || 'User'},\n\nYour PharmaHub password reset token is:\n${rawToken}\n\nValid until: ${expLabel} IST.\n\nIf you did not request this, ignore this email.`,
    html,
  });

  return { sent: true, messageId: info.messageId };
}

module.exports = { sendPasswordResetEmail };
