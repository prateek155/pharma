const { cacheDel } = require('../config/redis');
const { sendFcmNotification } = require('./fcmService');
const repo = require('../db/repository');

/**
 * Computes milliseconds until the next 22:00:00 IST (UTC+05:30).
 */
function msUntilNext10PmIst(now = new Date()) {
  const istOffsetMs = 5.5 * 60 * 60 * 1000;
  const istNow = new Date(now.getTime() + istOffsetMs);
  const nextRunIst = new Date(istNow);
  nextRunIst.setUTCHours(22, 0, 0, 0);
  if (nextRunIst.getTime() <= istNow.getTime()) {
    nextRunIst.setUTCDate(nextRunIst.getUTCDate() + 1);
  }
  return nextRunIst.getTime() - istNow.getTime();
}

function getPreviousIstDateString(now = new Date()) {
  const yesterday = new Date(now.getTime() - 24 * 60 * 60 * 1000);
  return repo.getIstDateString(yesterday);
}

/**
 * Runs pending daily sales -> medicines.quantity sync and notifies affected owners.
 */
async function executeDailySalesSync({
  pharmacyId = null,
  maxDate = null,
  triggerSource = 'scheduled_10pm',
  actorId = null,
  io = null,
} = {}) {
  const result = await repo.syncPendingDailySales({
    pharmacyId,
    maxDate,
    triggerSource,
    actorId,
  });

  for (const ph of result.affectedPharmacies) {
    if (ph.slug) {
      await cacheDel(`public:storefront:${ph.slug}`).catch(() => {});
    }
    await cacheDel(`owner:medicines:${ph.pharmacyId}`).catch(() => {});

    try {
      const ownerUser = await repo.getPharmacyOwnerUser(ph.pharmacyId);
      const title =
        triggerSource === 'manual_owner'
          ? 'Daily Stock Sync Completed'
          : '10 PM Auto Stock Sync Complete';
      const message = `${ph.entriesSynced} daily sales entr${
        ph.entriesSynced === 1 ? 'y' : 'ies'
      } (${ph.unitsDeducted} units) have been deducted from your medicine stock.`;

      let fcmResult = { sent: false, channel: 'in_app_realtime', messageId: null };
      if (ownerUser?.fcm_token) {
        fcmResult = await sendFcmNotification({
          token: ownerUser.fcm_token,
          title,
          body: message,
          data: { type: 'daily_sales_sync', pharmacyId: ph.pharmacyId },
        });
      }

      const savedNotif = await repo.createNotification({
        pharmacyId: ph.pharmacyId,
        recipientUserId: ownerUser?.id || null,
        senderId: actorId || null,
        senderName: 'PharmaHub Auto-Sync',
        title,
        message,
        fcmStatus: fcmResult.sent ? 'sent' : 'stored_in_app',
        fcmMessageId: fcmResult.messageId || null,
      });

      if (io) {
        io.to(`pharmacy:${ph.pharmacyId}`).emit('notification:new', savedNotif);
        io.to(`pharmacy:${ph.pharmacyId}`).emit('daily_sales:synced', {
          pharmacyId: ph.pharmacyId,
          entriesSynced: ph.entriesSynced,
          unitsDeducted: ph.unitsDeducted,
          runDate: result.runDate,
        });
      }
    } catch (err) {
      console.warn('[DailySalesSync] Notification failed:', err.message);
    }
  }

  return result;
}

/**
 * Starts the nightly 10:00 PM IST auto-sync scheduler and performs a safe
 * catch-up sync on startup ONLY for strictly past dates (< today IST).
 */
function startNightlySalesSyncScheduler(io) {
  // Catch-up for any overdue entries from yesterday or earlier if server was down at 10 PM
  const yesterdayIst = getPreviousIstDateString();
  executeDailySalesSync({
    maxDate: yesterdayIst,
    triggerSource: 'startup_catchup',
    io,
  })
    .then((res) => {
      if (res.entriesSynced > 0) {
        console.log(
          `[DailySalesSync] Catch-up synced ${res.entriesSynced} overdue entries across ${res.pharmaciesProcessed} pharmacy(ies).`
        );
      }
    })
    .catch((err) => console.warn('[DailySalesSync] Catch-up error:', err.message));

  const scheduleNext = () => {
    const delayMs = msUntilNext10PmIst();
    const timer = setTimeout(async () => {
      try {
        const res = await executeDailySalesSync({
          maxDate: repo.getIstDateString(),
          triggerSource: 'scheduled_10pm',
          io,
        });
        console.log(
          `[DailySalesSync] 10:00 PM IST run complete: ${res.entriesSynced} entries, ${res.unitsDeducted} units deducted.`
        );
      } catch (err) {
        console.error('[DailySalesSync] Scheduled 10:00 PM run failed:', err.message);
      } finally {
        scheduleNext();
      }
    }, delayMs);
    timer.unref();
  };

  scheduleNext();
}

module.exports = {
  msUntilNext10PmIst,
  executeDailySalesSync,
  startNightlySalesSyncScheduler,
};
