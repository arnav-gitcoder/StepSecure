// Service tests. Run with `npm test` (needs Java 11 or later). They use the
// real Firebase Auth and Firestore emulators, and a fake messenger.
import { createServer } from 'node:http';
import { test, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { createApp } from '../src/app.js';
import { pushText } from '../src/notify.js';

initializeApp({ projectId: 'demo-stepsecure' });
const auth = getAuth();
const db = getFirestore();
const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`;

const messenger = {
  calls: [],
  answer: () => ({ success: true }),
  async sendEachForMulticast(message) {
    this.calls.push(message);
    const responses = message.tokens.map((t) => this.answer(t));
    return { responses, successCount: responses.filter((r) => r.success).length };
  },
};

let server;
let url;
const logged = [];

before(async () => {
  const log = { error: (line) => logged.push(line) };
  server = createServer(createApp({ auth, db, messaging: messenger, allowedOrigin: 'https://app.test', log }));
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  url = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());

/** Creates an account and returns a real ID token for it. */
async function signUp(uid, { verified = true } = {}) {
  await auth.createUser({ uid, email: `${uid}@example.com`, password: 'secret-1!', emailVerified: verified, displayName: uid });
  const res = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email: `${uid}@example.com`, password: 'secret-1!', returnSecureToken: true }),
  });
  return (await res.json()).idToken;
}

const post = (path, token) => fetch(url + path, {
  method: 'POST',
  headers: token ? { authorization: `Bearer ${token}` } : {},
});

let tokens;
beforeEach(async () => {
  messenger.calls = [];
  messenger.answer = () => ({ success: true });
  logged.length = 0;
  await fetch(`${AUTH}/emulator/v1/projects/demo-stepsecure/accounts`, { method: 'DELETE' });
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-stepsecure/databases/(default)/documents`, { method: 'DELETE' });
  tokens = { asha: await signUp('asha'), ravi: await signUp('ravi') };
  const now = Timestamp.now();
  await db.doc('wearers/asha').set({ name: 'Asha Verma', band: 'ok', lastSeen: now });
  await db.doc('wearers/asha/caregivers/ravi').set({ name: 'Ravi', linkedAt: now });
  await db.doc('users/ravi').set({ displayName: 'Ravi' });
  await db.doc('users/ravi/watching/asha').set({ name: 'Asha Verma' });
  await db.doc('users/ravi/devices/d1').set({ token: 'phone-1' });
  await db.doc('users/ravi/devices/d2').set({ token: 'phone-2' });
  await db.doc('wearers/asha/alerts/a1').set({ type: 'fall', status: 'pending', time: now });
});

test('a wearer\'s alert reaches every phone of a linked caregiver', async () => {
  const res = await post('/v1/alerts/a1/notify', tokens.asha);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { sent: 2 });
  const [m] = messenger.calls;
  assert.deepEqual(m.tokens.sort(), ['phone-1', 'phone-2']);
  assert.equal(m.notification.title, 'Asha may have fallen');
  assert.deepEqual(m.data, { wearerId: 'asha', alertId: 'a1' });
  assert.equal(m.android.priority, 'high');
  assert.equal(m.android.notification.channelId, 'caregiver_alerts');
  assert.ok(!JSON.stringify(m).includes('Verma'), 'surname must not reach the lock screen');
});

test('each state of an alert is pushed once', async () => {
  await post('/v1/alerts/a1/notify', tokens.asha);
  await post('/v1/alerts/a1/notify', tokens.asha);
  assert.equal(messenger.calls.length, 1);
  await db.doc('wearers/asha/alerts/a1').update({ status: 'cancelled' });
  await post('/v1/alerts/a1/notify', tokens.asha);
  assert.equal(messenger.calls.length, 2);
  assert.equal(messenger.calls[1].notification.title, 'Asha: false alarm');
});

test('two requests at the same moment still send once', async () => {
  await Promise.all([1, 2, 3].map(() => post('/v1/alerts/a1/notify', tokens.asha)));
  assert.equal(messenger.calls.length, 1);
});

test('nobody can push another person\'s alert', async () => {
  assert.equal((await post('/v1/alerts/a1/notify', tokens.ravi)).status, 404);
  assert.equal((await post('/v1/alerts/a1/notify')).status, 401);
  assert.equal((await post('/v1/alerts/a1/notify', 'made-up')).status, 401);
  const unverified = await signUp('mallory', { verified: false });
  assert.equal((await post('/v1/alerts/a1/notify', unverified)).status, 403);
  assert.equal(messenger.calls.length, 0);
});

test('phones that are gone are forgotten, others stay', async () => {
  messenger.answer = (t) => t === 'phone-1'
    ? { success: false, error: { code: 'messaging/registration-token-not-registered' } }
    : { success: true };
  assert.deepEqual(await (await post('/v1/alerts/a1/notify', tokens.asha)).json(), { sent: 1 });
  assert.equal((await db.doc('users/ravi/devices/d1').get()).exists, false);
  assert.equal((await db.doc('users/ravi/devices/d2').get()).exists, true);
});

test('if sending fails, the phone can ask again', async () => {
  messenger.answer = () => ({ success: false, error: { code: 'messaging/internal-error' } });
  assert.equal((await post('/v1/alerts/a1/notify', tokens.asha)).status, 500);
  assert.deepEqual(logged, ['Request failed: messaging/internal-error']);
  messenger.answer = () => ({ success: true });
  assert.deepEqual(await (await post('/v1/alerts/a1/notify', tokens.asha)).json(), { sent: 2 });
});

test('an acknowledged alert isn\'t pushed, and an unlinked caregiver gets nothing', async () => {
  await db.doc('wearers/asha/caregivers/ravi').delete();
  assert.deepEqual(await (await post('/v1/alerts/a1/notify', tokens.asha)).json(), { sent: 0 });
  await db.doc('wearers/asha/alerts/a2').set({ type: 'sos', status: 'acknowledged', time: Timestamp.now() });
  assert.equal((await (await post('/v1/alerts/a2/notify', tokens.asha)).json()).reason, 'already-acknowledged');
  assert.equal(messenger.calls.length, 0);
});

test('a phone gone wild is stopped at 40 pushes an hour', async () => {
  const batch = db.batch();
  for (let i = 0; i < 40; i++) batch.set(db.doc(`wearers/asha/pushes/old-${i}`), { at: Timestamp.now(), done: true });
  await batch.commit();
  assert.equal((await post('/v1/alerts/a1/notify', tokens.asha)).status, 429);
});

test('the words say how old a late alert is', () => {
  const now = Date.now();
  const at = (min) => Timestamp.fromMillis(now - min * 60000);
  assert.equal(pushText({ type: 'sos', status: 'pending', time: at(0) }, 'Asha', now).body, 'Asha pressed the SOS button. Call them now.');
  assert.match(pushText({ type: 'fall', status: 'pending', time: at(45) }, 'Asha', now).body, /about 45 minutes ago/);
  assert.equal(pushText({ type: 'fall', status: 'pending', time: at(0) }, '  ', now).title, 'The wearer may have fallen');
});

test('deleting a wearer removes everything on both sides', async () => {
  await db.doc('wearers/asha/contacts/c1').set({ name: 'X' });
  await db.doc('users/asha').set({ displayName: 'Asha' });
  await db.doc('invites/ABCD2345').set({ wearerId: 'asha' });
  assert.equal((await post('/v1/account/delete', tokens.asha)).status, 200);
  for (const p of ['wearers/asha', 'wearers/asha/alerts/a1', 'wearers/asha/contacts/c1',
    'wearers/asha/caregivers/ravi', 'users/asha', 'users/ravi/watching/asha', 'invites/ABCD2345']) {
    assert.equal((await db.doc(p).get()).exists, false, p);
  }
  assert.equal((await db.doc('users/ravi').get()).exists, true);
  await assert.rejects(auth.getUser('asha'));
});

test('deleting a caregiver removes their links and their name on alerts', async () => {
  await db.doc('wearers/asha/alerts/a1').update({ status: 'acknowledged', acknowledgedBy: 'ravi', acknowledgedByName: 'Ravi' });
  assert.equal((await post('/v1/account/delete', tokens.ravi)).status, 200);
  assert.equal((await db.doc('wearers/asha/caregivers/ravi').get()).exists, false);
  assert.equal((await db.doc('users/ravi/devices/d1').get()).exists, false);
  const alert = (await db.doc('wearers/asha/alerts/a1').get()).data();
  assert.equal(alert.acknowledgedByName, 'A former caregiver');
  assert.equal(alert.status, 'acknowledged');
});

test('deleting needs a recent sign-in', async () => {
  const old = createApp({
    db, messaging: messenger,
    auth: { verifyIdToken: async () => ({ uid: 'asha', email_verified: true, auth_time: Date.now() / 1000 - 3600 }) },
  });
  const res = { setHeader() {}, end(b) { this.body = b; } };
  await old({ method: 'POST', url: '/v1/account/delete', headers: { authorization: 'Bearer x' } }, res);
  assert.equal(res.statusCode, 401);
  assert.equal((await db.doc('wearers/asha').get()).exists, true);
});

test('health check, unknown paths and other websites', async () => {
  assert.equal((await fetch(`${url}/healthz`)).status, 200);
  assert.equal((await fetch(`${url}/nope`)).status, 404);
  assert.equal((await fetch(`${url}/v1/account/delete`)).status, 405);
  const from = (origin) => fetch(`${url}/healthz`, { headers: { origin } });
  assert.equal((await from('https://app.test')).headers.get('access-control-allow-origin'), 'https://app.test');
  assert.equal((await from('https://evil.test')).headers.get('access-control-allow-origin'), null);
});
