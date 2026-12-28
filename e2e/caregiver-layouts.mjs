// The caregiver's screens on five screen sizes, with real data. Saves a
// screenshot of each to SHOTS, and checks that the main parts are there.
import { mkdirSync } from 'node:fs';
import { chromium, Phone, AUTH, DB, PROJECT, clearCloud } from './helpers.mjs';

const SHOTS = process.env.SHOTS ?? '/tmp/layouts';
mkdirSync(SHOTS, { recursive: true });
const PASSWORD = 'step-1-secure!';
const EMAIL = 'layout@example.com';

/** Writes past the security rules, which the emulator allows for "owner". */
async function put(path, fields) {
  const res = await fetch(`${DB}/v1/projects/${PROJECT}/databases/(default)/documents/${path}`, {
    method: 'PATCH',
    headers: { authorization: 'Bearer owner', 'content-type': 'application/json' },
    body: JSON.stringify({ fields }),
  });
  if (!res.ok) throw new Error(await res.text());
}
const s = (stringValue) => ({ stringValue });
const n = (integerValue) => ({ integerValue });
const t = (minutesAgo) => ({ timestampValue: new Date(Date.now() - minutesAgo * 60000).toISOString() });

await clearCloud();
const account = async (path, body) => (await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/${path}`, {
  method: 'POST', headers: { authorization: 'Bearer owner', 'content-type': 'application/json' }, body: JSON.stringify(body),
})).json();
const { localId: uid } = await account(`projects/${PROJECT}/accounts`, {
  email: EMAIL, password: PASSWORD, displayName: 'Kiran', emailVerified: true,
});
const people = [
  ['w1', 'Asha Verma', 'ok', 1, 82], ['w2', 'Balwinder Singh Randhawa', 'bandLost', 3, 41], ['w3', 'Chitra', 'ok', 45, 60],
];
for (const [id, name, band, seen, battery] of people) {
  await put(`wearers/${id}`, { name: s(name), band: s(band), battery: n(battery), lastSeen: t(seen) });
  await put(`wearers/${id}/caregivers/${uid}`, { name: s('Kiran'), linkedAt: t(9000) });
  await put(`users/${uid}/watching/${id}`, { name: s(name), linkedAt: t(9000) });
  await put(`wearers/${id}/contacts/c1`, { name: s('Ravi'), phone: s('+919800000001'), relation: s('Son'), priority: n(0) });
  for (let i = 0; i < 6; i++) {
    await put(`wearers/${id}/alerts/${id}${i}`, {
      type: s(i % 2 ? 'sos' : 'fall'),
      status: s(id === 'w1' && i === 0 ? 'pending' : i % 3 ? 'acknowledged' : 'cancelled'),
      time: t(4 + i * 1500), receivedAt: t(4 + i * 1500),
      contactsReached: n(2), contactsTotal: n(2), acknowledgedByName: s('Kiran'),
    });
  }
}

const devices = {
  small: [320, 568], phone: [390, 844], sideways: [844, 390], tablet: [800, 1280], desktop: [1280, 800],
};
const browser = await chromium.launch();
let failed = false;
async function device(name, [width, height]) {
  const p = await Phone.open(browser, name, { width, height, deviceScaleFactor: 1 });
  try {
    await p.tap(/I look after someone/);
    await p.type('Email', EMAIL);
    await p.type('Password', PASSWORD);
    await p.tap('Sign in');
    await p.sees(/Asha Verma: Fall detected/);
    await p.sees(/No report from the phone/);
    await p.shot(`${SHOTS}/${name}-1-status.png`);
    await p.tab(/History/);
    await p.sees(/False alarms/);
    await p.shot(`${SHOTS}/${name}-2-history.png`);
    await p.tab(/Alerts/);
    await p.tap(/Asha Verma: Fall detected/);
    await p.sees(/What we know/);
    await p.shot(`${SHOTS}/${name}-3-alert.png`);
    if (p.errors.length) throw new Error(p.errors[0]);
    console.log(`ok - ${name} ${width}x${height}`);
  } catch (e) {
    failed = true;
    console.log(`not ok - ${name}: ${e.message}`);
  }
  await p.context.close();
}
await Promise.all(Object.entries(devices).slice(0, 3).map(([k, v]) => device(k, v)));
await Promise.all(Object.entries(devices).slice(3).map(([k, v]) => device(k, v)));
await browser.close();
process.exitCode = failed ? 1 : 0;
