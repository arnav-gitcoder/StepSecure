// Security rules tests. Run with `npm test` (needs Java 11 or later).
// Each test names the attack or mistake it guards against.
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, setDoc, updateDoc, deleteDoc, collection, getDocs,
  serverTimestamp, Timestamp, writeBatch,
} from 'firebase/firestore';

const WEARER = 'wearer';
const CARER = 'carer'; // linked
const STRANGER = 'stranger'; // signed in, not linked
const CODE = 'ABCD2345';
const EXPIRED = 'EXPD2345';
const minutes = (n) => Timestamp.fromMillis(Date.now() + n * 60000);
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-stepsecure',
    firestore: { rules: readFileSync('firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 },
  });
});
after(async () => env?.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const now = Timestamp.now();
    await setDoc(doc(db, `users/${CARER}`), { displayName: 'Carer', createdAt: now });
    await setDoc(doc(db, `users/${CARER}/watching/${WEARER}`), { name: 'Asha', linkedAt: now });
    await setDoc(doc(db, `users/${CARER}/devices/d1`), { token: 'x'.repeat(20), updatedAt: now });
    await setDoc(doc(db, `wearers/${WEARER}`), { name: 'Asha', band: 'ok', lastSeen: now });
    await setDoc(doc(db, `wearers/${WEARER}/caregivers/${CARER}`), { name: 'Carer', code: 'USEDCODE', linkedAt: now });
    await setDoc(doc(db, `wearers/${WEARER}/alerts/a1`), { type: 'fall', status: 'pending', time: now, receivedAt: now });
    await setDoc(doc(db, `wearers/${WEARER}/contacts/c1`), { name: 'Ravi', phone: '+919876543210', relation: 'Son', priority: 0 });
    await setDoc(doc(db, `invites/${CODE}`), { wearerId: WEARER, wearerName: 'Asha', createdAt: now, expiresAt: minutes(10) });
    await setDoc(doc(db, `invites/${EXPIRED}`), { wearerId: WEARER, wearerName: 'Asha', createdAt: minutes(-30), expiresAt: minutes(-15) });
  });
});

const as = (uid, claims = { email_verified: true }) => env.authenticatedContext(uid, claims).firestore();
const anon = () => env.unauthenticatedContext().firestore();
const alertDoc = (db, id = 'a1') => doc(db, `wearers/${WEARER}/alerts/${id}`);

// Links a caregiver the way the app does, with optional changes.
function redeem(uid, code, { wearer = WEARER, keepCode = false, link = {} } = {}) {
  const db = as(uid);
  const batch = writeBatch(db);
  batch.set(doc(db, `wearers/${wearer}/caregivers/${uid}`), { name: 'New', code, linkedAt: serverTimestamp(), ...link });
  batch.set(doc(db, `users/${uid}/watching/${wearer}`), { name: 'Asha', linkedAt: serverTimestamp() });
  if (!keepCode) batch.delete(doc(db, `invites/${code}`));
  return batch.commit();
}

// ---------- Who can read what ----------

for (const [who, db] of [['anonymous visitor', anon], ['stranger', () => as(STRANGER)],
  ['linked caregiver with an unverified email', () => as(CARER, { email_verified: false })]]) {
  test(`${who} can't read a wearer, alerts or contacts`, async () => {
    await assertFails(getDoc(doc(db(), `wearers/${WEARER}`)));
    await assertFails(getDocs(collection(db(), `wearers/${WEARER}/alerts`)));
    await assertFails(getDocs(collection(db(), `wearers/${WEARER}/contacts`)));
    await assertFails(getDocs(collection(db(), `wearers/${WEARER}/caregivers`)));
  });
}

test('wearer and linked caregiver can read status, alerts and contacts', async () => {
  for (const uid of [WEARER, CARER]) {
    await assertSucceeds(getDoc(doc(as(uid), `wearers/${WEARER}`)));
    await assertSucceeds(getDocs(collection(as(uid), `wearers/${WEARER}/alerts`)));
    await assertSucceeds(getDocs(collection(as(uid), `wearers/${WEARER}/contacts`)));
  }
});

test("a caregiver can't see who the other caregivers are", async () => {
  await assertFails(getDocs(collection(as(CARER), `wearers/${WEARER}/caregivers`)));
});

test("nobody can read another person's profile, links or push tokens", async () => {
  for (const path of [`users/${CARER}`, `users/${CARER}/watching/${WEARER}`, `users/${CARER}/devices/d1`]) {
    await assertFails(getDoc(doc(as(STRANGER), path)));
    await assertFails(getDoc(doc(as(WEARER), path)));
    await assertSucceeds(getDoc(doc(as(CARER), path)));
  }
});

test('unlisted paths are refused', async () => {
  await assertFails(setDoc(doc(as(WEARER), 'misc/x'), { a: 1 }));
  await assertFails(setDoc(doc(as(WEARER), `wearers/${WEARER}/other/x`), { a: 1 }));
});

// ---------- Linking ----------

test('a valid code links a caregiver, once', async () => {
  await assertSucceeds(redeem(STRANGER, CODE));
  await assertSucceeds(getDoc(doc(as(STRANGER), `wearers/${WEARER}`)));
  await assertFails(redeem('someone-else', CODE));
});

test("a link can't be made with an expired, unknown or kept code", async () => {
  await assertFails(redeem(STRANGER, EXPIRED));
  await assertFails(redeem(STRANGER, 'ZZZZ2345'));
  await assertFails(redeem(STRANGER, CODE, { keepCode: true }));
});

test("a code for one wearer can't open another", async () => {
  await assertFails(redeem(STRANGER, CODE, { wearer: 'other-wearer' }));
});

test("a caregiver can't add a link for someone else or invent one without a code", async () => {
  const db = as(STRANGER);
  await assertFails(setDoc(doc(db, `wearers/${WEARER}/caregivers/${STRANGER}`), { name: 'x', linkedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(db, `users/${STRANGER}/watching/${WEARER}`), { name: 'x', linkedAt: serverTimestamp() }));
  await assertFails(redeem(STRANGER, CODE, { link: { admin: true } }));
});

test('codes can be looked up but never listed', async () => {
  await assertSucceeds(getDoc(doc(as(STRANGER), `invites/${CODE}`)));
  await assertFails(getDocs(collection(as(STRANGER), 'invites')));
  await assertFails(getDoc(doc(anon(), `invites/${CODE}`)));
});

test('a wearer can create a short-lived code only for themselves', async () => {
  const make = (uid, code, extra = {}) => setDoc(doc(as(uid), `invites/${code}`), {
    wearerId: uid, wearerName: 'Asha', createdAt: serverTimestamp(), expiresAt: minutes(15), ...extra,
  });
  await assertSucceeds(make(WEARER, 'GDCD2345'));
  await assertFails(make(STRANGER, 'GDCE2345', { wearerId: WEARER }));
  await assertFails(make(WEARER, 'GDCF2345', { expiresAt: minutes(600) }));
  await assertFails(make(WEARER, 'short'));
});

test("a stranger can't delete a code to block a link", async () => {
  await assertFails(deleteDoc(doc(as(STRANGER), `invites/${CODE}`)));
  await assertSucceeds(deleteDoc(doc(as(WEARER), `invites/${CODE}`)));
});

test('either side can end a link, and access stops at once', async () => {
  const db = as(WEARER);
  const batch = writeBatch(db);
  batch.delete(doc(db, `wearers/${WEARER}/caregivers/${CARER}`));
  batch.delete(doc(db, `users/${CARER}/watching/${WEARER}`));
  await assertSucceeds(batch.commit());
  await assertFails(getDoc(doc(as(CARER), `wearers/${WEARER}`)));
});

test('a caregiver can leave, a stranger can remove nobody', async () => {
  await assertFails(deleteDoc(doc(as(STRANGER), `wearers/${WEARER}/caregivers/${CARER}`)));
  await assertSucceeds(deleteDoc(doc(as(CARER), `wearers/${WEARER}/caregivers/${CARER}`)));
});

// ---------- Alerts ----------

const newAlert = (extra = {}) => ({ type: 'sos', status: 'pending', time: Timestamp.now(), receivedAt: serverTimestamp(), ...extra });

test('only the wearer can raise an alert', async () => {
  await assertSucceeds(setDoc(alertDoc(as(WEARER), 'n1'), newAlert()));
  await assertFails(setDoc(alertDoc(as(CARER), 'n2'), newAlert()));
  await assertFails(setDoc(alertDoc(as(STRANGER), 'n3'), newAlert()));
});

test('an alert from an offline phone is accepted late', async () => {
  await assertSucceeds(setDoc(alertDoc(as(WEARER), 'late'), newAlert({ time: minutes(-300) })));
});

test("an alert can't carry a location, an unknown type or a finished state", async () => {
  await assertFails(setDoc(alertDoc(as(WEARER), 'b1'), newAlert({ latitude: 28.6 })));
  await assertFails(setDoc(alertDoc(as(WEARER), 'b2'), newAlert({ type: 'other' })));
  await assertFails(setDoc(alertDoc(as(WEARER), 'b3'), newAlert({ status: 'acknowledged' })));
});

const ack = (uid, extra = {}) => ({
  status: 'acknowledged', acknowledgedBy: uid, acknowledgedByName: 'Carer', acknowledgedAt: serverTimestamp(), ...extra,
});

test('a linked caregiver can acknowledge, once', async () => {
  await assertSucceeds(updateDoc(alertDoc(as(CARER)), ack(CARER)));
  await assertFails(updateDoc(alertDoc(as(CARER)), ack(CARER)));
});

test("acknowledging can't be faked, back-dated or used to rewrite the alert", async () => {
  await assertFails(updateDoc(alertDoc(as(STRANGER)), ack(STRANGER)));
  await assertFails(updateDoc(alertDoc(as(CARER)), ack('someone-else')));
  await assertFails(updateDoc(alertDoc(as(CARER)), ack(CARER, { acknowledgedAt: Timestamp.fromMillis(1000) })));
  await assertFails(updateDoc(alertDoc(as(CARER)), ack(CARER, { type: 'sos' })));
  await assertFails(updateDoc(alertDoc(as(CARER)), { status: 'pending' }));
});

test('only the wearer can call a false alarm, also after it was acknowledged', async () => {
  const cancel = { status: 'cancelled', cancelledAt: serverTimestamp() };
  await assertFails(updateDoc(alertDoc(as(CARER)), cancel));
  await assertSucceeds(updateDoc(alertDoc(as(CARER)), ack(CARER)));
  await assertSucceeds(updateDoc(alertDoc(as(WEARER)), cancel));
  await assertFails(updateDoc(alertDoc(as(CARER)), ack(CARER)));
});

test('the SMS result must make sense and come from the wearer', async () => {
  await assertFails(updateDoc(alertDoc(as(CARER)), { contactsReached: 1, contactsTotal: 2 }));
  await assertFails(updateDoc(alertDoc(as(WEARER)), { contactsReached: 3, contactsTotal: 2 }));
  await assertSucceeds(updateDoc(alertDoc(as(WEARER)), { contactsReached: 1, contactsTotal: 2 }));
});

test('alerts can never be deleted from the app', async () => {
  await assertFails(deleteDoc(alertDoc(as(WEARER))));
  await assertFails(deleteDoc(alertDoc(as(CARER))));
});

// ---------- Status, contacts, profile, push tokens ----------

test("only the wearer's phone can report the band's status, with real times", async () => {
  const status = { name: 'Asha', band: 'ok', battery: 80, lastSeen: serverTimestamp() };
  await assertSucceeds(setDoc(doc(as(WEARER), `wearers/${WEARER}`), status));
  await assertFails(setDoc(doc(as(CARER), `wearers/${WEARER}`), status));
  await assertFails(setDoc(doc(as(WEARER), `wearers/${WEARER}`), { ...status, lastSeen: minutes(60) }));
  await assertFails(setDoc(doc(as(WEARER), `wearers/${WEARER}`), { ...status, battery: 500 }));
  await assertFails(setDoc(doc(as(WEARER), `wearers/${WEARER}`), { ...status, accelX: 1 }));
});

test('contacts are checked, and a caregiver can only read them', async () => {
  const c = (db, id = 'c2') => doc(db, `wearers/${WEARER}/contacts/${id}`);
  const good = { name: 'Meera', phone: '+14155550123', relation: '', priority: 1 };
  await assertSucceeds(setDoc(c(as(WEARER)), good));
  await assertFails(setDoc(c(as(CARER)), good));
  await assertFails(deleteDoc(c(as(CARER), 'c1')));
  await assertFails(setDoc(c(as(WEARER)), { ...good, phone: '98765' }));
  await assertFails(setDoc(c(as(WEARER)), { ...good, name: '' }));
  await assertFails(setDoc(c(as(WEARER)), { ...good, note: 'x' }));
  await assertSucceeds(deleteDoc(c(as(WEARER), 'c1')));
});

test('a profile can be made at sign-up and grants no extra role', async () => {
  const fresh = () => as('new', { email_verified: false });
  const p = { displayName: 'New', createdAt: serverTimestamp() };
  await assertFails(setDoc(doc(fresh(), 'users/new'), { ...p, role: 'admin' }));
  await assertFails(setDoc(doc(fresh(), 'users/other'), p));
  await assertSucceeds(setDoc(doc(fresh(), 'users/new'), p));
  await assertSucceeds(updateDoc(doc(fresh(), 'users/new'), { displayName: 'Newer' }));
  await assertFails(updateDoc(doc(fresh(), 'users/new'), { createdAt: serverTimestamp() }));
});

test('push tokens belong to their owner', async () => {
  const token = { token: 't'.repeat(30), updatedAt: serverTimestamp() };
  await assertSucceeds(setDoc(doc(as(CARER), `users/${CARER}/devices/d2`), token));
  await assertFails(setDoc(doc(as(STRANGER), `users/${CARER}/devices/d3`), token));
});
