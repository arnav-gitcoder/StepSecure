import { cert, getApps, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';

/** Pretends to send. Used with the emulators, which have no messaging. */
const printingMessenger = {
  async sendEachForMulticast({ tokens, notification }) {
    console.log(`PUSH to ${tokens.length} phone(s): ${notification.title} / ${notification.body}`);
    return { successCount: tokens.length, responses: tokens.map(() => ({ success: true })) };
  },
};

/** Connects with the settings described in docs/deployment.md. */
export function connect(env = process.env) {
  const local = Boolean(env.FIRESTORE_EMULATOR_HOST);
  if (getApps().length === 0) {
    if (local) {
      initializeApp({ projectId: env.GCLOUD_PROJECT ?? 'demo-stepsecure' });
    } else {
      if (!env.FIREBASE_SERVICE_ACCOUNT) throw new Error('FIREBASE_SERVICE_ACCOUNT is not set');
      initializeApp({ credential: cert(JSON.parse(env.FIREBASE_SERVICE_ACCOUNT)) });
    }
  }
  return {
    auth: getAuth(),
    db: getFirestore(),
    messaging: local ? printingMessenger : getMessaging(),
    allowedOrigin: env.ALLOWED_ORIGIN ?? '',
  };
}
