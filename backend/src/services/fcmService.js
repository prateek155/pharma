const { getFirebaseServices } = require('../config/firebase');

/**
 * Sends a push notification to a pharmacy owner via Firebase Cloud Messaging (FCM).
 * Always degrades gracefully when Firebase Admin credentials or owner FCM token
 * are not configured yet (the message is still persisted in DB + emitted via Socket.IO
 * so the owner immediately receives it inside their portal).
 */
async function sendFcmNotification({ token, title, body, data = {} }) {
  const { messaging } = getFirebaseServices();

  if (!messaging) {
    return {
      sent: false,
      channel: 'in_app_realtime',
      reason: 'FCM not configured in this environment — delivered via portal inbox & Socket.IO.',
    };
  }

  if (!token) {
    return {
      sent: false,
      channel: 'in_app_realtime',
      reason: 'Owner device has no registered FCM token yet — delivered via portal inbox & Socket.IO.',
    };
  }

  try {
    const messageId = await messaging.send({
      token,
      notification: { title, body },
      data: Object.fromEntries(
        Object.entries(data).map(([k, v]) => [String(k), String(v ?? '')])
      ),
      android: { priority: 'high' },
      webpush: {
        notification: { title, body },
      },
    });
    return {
      sent: true,
      channel: 'fcm',
      messageId,
    };
  } catch (err) {
    return {
      sent: false,
      channel: 'in_app_realtime',
      reason: `FCM send failed (${err.message}) — delivered via portal inbox & Socket.IO.`,
    };
  }
}

module.exports = { sendFcmNotification };
