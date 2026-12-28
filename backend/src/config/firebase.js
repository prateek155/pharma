const admin = require('firebase-admin');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const env = require('./env');

let firebaseApp = null;
let firestoreDb = null;
let messagingClient = null;
let initialized = false;

function initFirebase() {
  if (initialized) {
    return {
      app: firebaseApp,
      auth: firebaseApp ? admin.auth(firebaseApp) : null,
      firestore: firestoreDb,
      messaging: messagingClient,
    };
  }
  initialized = true;

  try {
    if (env.firebase.projectId && env.firebase.clientEmail && env.firebase.privateKey) {
      firebaseApp = admin.initializeApp({
        credential: admin.credential.cert({
          projectId: env.firebase.projectId,
          clientEmail: env.firebase.clientEmail,
          privateKey: env.firebase.privateKey,
        }),
      });
    } else if (env.firebase.credentialsPath) {
      firebaseApp = admin.initializeApp({
        credential: admin.credential.applicationDefault(),
      });
    } else {
      console.warn('[Firebase] Credentials not configured — running in dev mock vault/auth/FCM mode.');
      return { app: null, auth: null, firestore: null, messaging: null };
    }

    firestoreDb = getFirestore(firebaseApp, env.firebase.databaseId || '(default)');
    messagingClient = getMessaging(firebaseApp);
    console.log('[Firebase] Admin SDK, Firestore vault & FCM initialized.');
    return {
      app: firebaseApp,
      auth: admin.auth(firebaseApp),
      firestore: firestoreDb,
      messaging: messagingClient,
    };
  } catch (err) {
    console.error('[Firebase] Failed to initialize:', err.message);
    return { app: null, auth: null, firestore: null, messaging: null };
  }
}

function getFirebaseServices() {
  return initFirebase();
}

module.exports = { initFirebase, getFirebaseServices };
