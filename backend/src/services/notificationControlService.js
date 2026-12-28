const fs = require('fs/promises');
const path = require('path');
const env = require('../config/env');

async function readNotificationControl() {
  try {
    const raw = await fs.readFile(env.notificationControlFile, 'utf8');
    return JSON.parse(raw);
  } catch (err) {
    return {
      version: '1.0.0',
      updatedAt: new Date().toISOString(),
      updatedBy: 'system',
      channels: {
        inApp: { enabled: true, weeklyReminderEnabled: true, expiryAlertEnabled: true, lowStockAlertEnabled: true, subscriptionAlertEnabled: true },
        whatsapp: { enabled: false, provider: 'meta_cloud_api', dailyLimitPerPharmacy: 5 },
        email: { enabled: true, fromAddress: 'no-reply@pharmahub.in', sendCredentialsOnCreate: true, sendSubdomainReleaseNotice: true },
      },
      schedules: {
        weeklyUpdateReminderDay: 'SATURDAY',
        weeklyUpdateReminderHour: 18,
        monthlyComplianceAuditDay: 1,
        passwordResetWarningHoursBeforeDeadline: 4,
        expiryWarningDays: 30,
        lowStockThresholdDefault: 10,
      },
      messages: {
        weeklyReminder: 'Please update your weekly medicine records.',
        passwordChangeReminder: 'Please update your password within 24 hours.',
        profileIncompleteReminder: 'Complete your pharmacy profile to unlock subdomain access.',
        subdomainReleased: 'Your public pharmacy subdomain is now live.',
      },
    };
  }
}

async function writeNotificationControl(nextConfig, updatedBy) {
  const current = await readNotificationControl();
  const merged = {
    ...current,
    ...nextConfig,
    channels: {
      inApp: { ...(current.channels?.inApp || {}), ...(nextConfig.channels?.inApp || {}) },
      whatsapp: { ...(current.channels?.whatsapp || {}), ...(nextConfig.channels?.whatsapp || {}) },
      email: { ...(current.channels?.email || {}), ...(nextConfig.channels?.email || {}) },
    },
    schedules: { ...(current.schedules || {}), ...(nextConfig.schedules || {}) },
    messages: { ...(current.messages || {}), ...(nextConfig.messages || {}) },
    updatedAt: new Date().toISOString(),
    updatedBy: updatedBy || 'super_admin',
  };

  await fs.mkdir(path.dirname(env.notificationControlFile), { recursive: true });
  await fs.writeFile(env.notificationControlFile, JSON.stringify(merged, null, 2), 'utf8');
  return merged;
}

module.exports = { readNotificationControl, writeNotificationControl };
