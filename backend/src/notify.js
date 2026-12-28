import { Timestamp } from 'firebase-admin/firestore';
import { HttpError } from './http-error.js';

const MAX_PUSHES_PER_HOUR = 40;
const CLAIM_SECONDS = 60;
const TOKENS_PER_CALL = 500;
const DEAD_TOKEN = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

/** The words on the lock screen. First name only: anyone nearby can read it. */
export function pushText(alert, fullName, now = Date.now()) {
  const name = (fullName ?? '').trim().split(/\s+/)[0] || 'The wearer';
  if (alert.status === 'cancelled') {
    return { title: `${name}: false alarm`, body: 'They cancelled the alert and say they are OK.' };
  }
  const minutes = Math.floor((now - alert.time.toMillis()) / 60000);
  // The wearer's phone may have been offline when it happened.
  const when = minutes >= 3 ? ` about ${minutes} minutes ago` : '';
  return alert.type === 'sos'
    ? { title: `SOS from ${name}`, body: `${name} pressed the SOS button${when}. Call them now.` }
    : { title: `${name} may have fallen`, body: `The band detected a fall${when}. Call them now.` };
}

/**
 * Pushes one alert to every linked caregiver. Each state of an alert (raised,
 * false alarm) goes out once, however often the phone asks.
 */
export async function notifyCaregivers({ db, messaging, wearerId, alertId }) {
  const wearerRef = db.collection('wearers').doc(wearerId);
  const [wearer, alertDoc] = await db.getAll(wearerRef, wearerRef.collection('alerts').doc(alertId));
  if (!alertDoc.exists) throw new HttpError(404, 'no-such-alert');
  const alert = alertDoc.data();
  if (alert.status === 'acknowledged') return { sent: 0, reason: 'already-acknowledged' };

  const pushes = wearerRef.collection('pushes');
  const claim = pushes.doc(`${alertId}-${alert.status}`);
  const claimed = await db.runTransaction(async (tx) => {
    const now = Timestamp.now();
    const hourAgo = Timestamp.fromMillis(now.toMillis() - 3600_000);
    const [before, recent] = await Promise.all([
      tx.get(claim),
      tx.get(pushes.where('at', '>', hourAgo).count()),
    ]);
    if (before.exists) {
      const { done, at } = before.data();
      if (done || now.seconds - at.seconds < CLAIM_SECONDS) return false;
    }
    if (recent.data().count >= MAX_PUSHES_PER_HOUR) throw new HttpError(429, 'too-many');
    tx.set(claim, { at: now, done: false });
    return true;
  });
  if (!claimed) return { sent: 0, reason: 'already-sent' };

  try {
    const sent = await sendToCaregivers({ db, messaging, wearerRef, alertId, text: pushText(alert, wearer.data()?.name) });
    await claim.update({ done: true });
    return { sent };
  } catch (error) {
    // Let the phone try again.
    await claim.delete().catch(() => {});
    throw error;
  }
}

async function sendToCaregivers({ db, messaging, wearerRef, alertId, text }) {
  const caregivers = await wearerRef.collection('caregivers').get();
  const lists = await Promise.all(
    caregivers.docs.map((c) => db.collection('users').doc(c.id).collection('devices').get()),
  );
  const devices = lists.flatMap((l) => l.docs).filter((d) => typeof d.data().token === 'string');

  let sent = 0;
  let temporary = null;
  for (let i = 0; i < devices.length; i += TOKENS_PER_CALL) {
    const batch = devices.slice(i, i + TOKENS_PER_CALL);
    const result = await messaging.sendEachForMulticast({
      tokens: batch.map((d) => d.data().token),
      notification: text,
      data: { wearerId: wearerRef.id, alertId },
      android: {
        priority: 'high',
        ttl: 6 * 3600_000,
        // The same tag, so "false alarm" replaces "may have fallen".
        notification: { channelId: 'caregiver_alerts', tag: alertId, defaultSound: true },
      },
    });
    sent += result.successCount;
    await Promise.all(result.responses.map(async (r, j) => {
      if (r.success) return;
      if (DEAD_TOKEN.has(r.error?.code)) await batch[j].ref.delete();
      else temporary = r.error;
    }));
  }
  // Nobody got it although they have phones: worth another try.
  if (sent === 0 && temporary) throw temporary;
  return sent;
}
