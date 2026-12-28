// The whole product, end to end: a wearer's phone and a caregiver's phone in
// two browsers, with a simulated band, the Firebase emulators and the real
// service. See docs/testing.md for how to run it.
import assert from 'node:assert/strict';
import { mkdirSync } from 'node:fs';
import { chromium, Phone, verifyEmail, clearCloud } from './helpers.mjs';

const SHOTS = process.env.SHOTS;
if (SHOTS) mkdirSync(SHOTS, { recursive: true });
let step = 0;
const shot = (phone, name) =>
  SHOTS && phone.shot(`${SHOTS}/${String(++step).padStart(2, '0')}-${name}.png`);

const results = [];
async function check(name, run) {
  const start = Date.now();
  await run();
  results.push(name);
  console.log(`ok ${results.length} - ${name} (${((Date.now() - start) / 1000).toFixed(1)} s)`);
}

async function register(phone, name, email) {
  await phone.tap(/Create an account/);
  await phone.sees('Repeat the password');
  await phone.type('Your name', name);
  await phone.type('Email', email);
  await phone.type('Password', 'step-1-secure!');
  await phone.type('Repeat the password', 'step-1-secure!');
  await phone.tap('Create account');
  await phone.sees(/We sent a link/);
  await verifyEmail(email);
}

const back = (phone) => phone.tap('Back');

await clearCloud();
const browser = await chromium.launch();
const wearer = await Phone.open(browser, 'wearer');
const carer = await Phone.open(browser, 'caregiver');
try {
  await check('wearer sets up name, contact and band without an account', async () => {
    await shot(wearer, 'role');
    await wearer.tap(/I wear the band/);
    await wearer.sees('Set up your alerts');
    assert.ok(await wearer.button('Start using StepSecure').isDisabled());
    await wearer.type('Name', 'Asha Verma');
    await wearer.tap('Add contact');
    await wearer.sees('Mobile number');
    // A bad number is refused with a reason.
    await wearer.type('Name', 'Ravi');
    await wearer.type('Mobile number', '12345');
    await wearer.tap('Save');
    await wearer.sees(/Enter a full mobile number/);
    await wearer.type('Mobile number', '98000 00001');
    await wearer.tap('Save');
    await wearer.sees(/1 added/);
    await wearer.tap('Connect a band');
    await wearer.tap('Use the simulated band');
    await shot(wearer, 'setup');
    await wearer.tap('Start using StepSecure');
    await wearer.sees(/Monitoring for falls/);
    await wearer.sees(/Movement:/);
    await shot(wearer, 'home');
  });

  await check('everything is still there after a restart', async () => {
    await wearer.load();
    await wearer.sees(/Monitoring for falls/);
    await wearer.tap('Emergency contacts');
    await wearer.sees(/\+919800000001/);
    await wearer.tap('Add contact');
    await wearer.type('Name', 'Meera');
    await wearer.type('Mobile number', '+91 98000 00002');
    await wearer.tap('Save');
    await wearer.sees(/Meera/);
    await shot(wearer, 'contacts');
    await back(wearer);
  });

  await check('a demo shows the alarm and sends nothing', async () => {
    await wearer.tap(/Try a demo fall/);
    await wearer.sees('Did you fall?');
    await wearer.sees(/DEMO/);
    await shot(wearer, 'countdown-demo');
    await wearer.sees('Demo finished');
    await wearer.tap('Close');
    assert.equal(wearer.sms.length, 0);
  });

  await check('a short press on SOS does nothing, holding it alerts', async () => {
    await wearer.hold(/^SOS/, 500);
    await wearer.sees(/Keep holding/);
    assert.equal(wearer.sms.length, 0);
    await wearer.hold(/^SOS/, 1900);
    await wearer.sees('Alert sent to 2 of 2 contacts');
    assert.equal(wearer.sms.length, 2);
    assert.match(wearer.sms[0], /\+919800000001/);
    assert.match(wearer.sms[0], /pressed the SOS button/);
    assert.match(wearer.sms[0], /maps\.google\.com/);
    await shot(wearer, 'sos-sent');
    await wearer.tap('Close');
    await wearer.sees(/Monitoring for falls/);
  });

  await check('wearer makes an account and creates a code', async () => {
    await wearer.tap('Settings');
    await wearer.tap(/Share with a caregiver/);
    await register(wearer, 'Asha Verma', 'asha@example.com');
    await wearer.sees('Create a code');
    await wearer.tap('Create a code');
    await wearer.sees(/Works once/);
    await shot(wearer, 'code');
  });

  const codeOf = async (phone) =>
    (await phone.screenText()).match(/\b([A-HJKMNP-Z2-9]{4}) ([A-HJKMNP-Z2-9]{4})\b/)?.[0]
    ?? (await phone.screenText()).match(/\b(?:[A-HJKMNP-Z2-9] ){7}[A-HJKMNP-Z2-9]\b/)?.[0].replaceAll(' ', '');

  await check('caregiver registers, a wrong code is refused, the right one links', async () => {
    const code = await codeOf(wearer);
    assert.ok(code, 'code is on screen');
    await carer.tap(/I look after someone/);
    await register(carer, 'Kiran', 'kiran@example.com');
    await carer.sees(/Link with the person/);
    await carer.tap('Enter a code');
    await carer.type('Code', 'ABCD 2345');
    await carer.tap('Link');
    await carer.sees(/isn't valid/);
    await carer.type('Code', code.toLowerCase());
    await carer.tap('Link');
    await carer.sees(/Asha Verma/);
    await carer.sees(/Monitoring for falls/);
    await shot(carer, 'caregiver-status');
    await wearer.sees('Kiran');
    await shot(wearer, 'caregivers');
    await back(wearer);
    await back(wearer);
  });

  await check('a fall reaches the contacts and the caregiver', async () => {
    const before = wearer.sms.length;
    await wearer.tap('Simulator');
    await shot(wearer, 'simulator');
    await wearer.tap(/^Fall\b(?!, then)/);
    await wearer.sees('Did you fall?');
    await shot(wearer, 'countdown');
    await wearer.sees('Alert sent to 2 of 2 contacts');
    assert.equal(wearer.sms.length, before + 2);
    await wearer.sees(/shared with 1 caregiver/);
    await carer.sees(/Asha Verma: Fall detected/);
    await shot(carer, 'caregiver-alert');
  });

  await check('the caregiver acknowledges and the wearer sees who', async () => {
    await carer.tap(/Asha Verma: Fall detected/);
    await carer.sees(/SMS sent to 2 of 2/);
    await carer.sees('Meera');
    await shot(carer, 'alert-detail');
    await carer.tap("I'm dealing with this");
    await carer.sees(/Acknowledged by Kiran/);
    await wearer.sees(/Kiran has seen your alert/);
    await shot(wearer, 'acknowledged');
    await back(carer);
  });

  await check('a false alarm is told to the contacts and the caregiver', async () => {
    const before = wearer.sms.length;
    await wearer.tap(/false alarm/);
    await carer.tab(/History/);
    await carer.sees(/False alarm/);
    await wearer.page.waitForTimeout(1500);
    const sent = wearer.sms.slice(before);
    assert.equal(sent.length, 2);
    assert.match(sent[0], /FALSE ALARM/);
    await shot(carer, 'history');
  });

  await check('a fall cancelled in time tells nobody', async () => {
    const before = wearer.sms.length;
    await wearer.tap(/^Fall\b(?!, then)/);
    await wearer.sees('Did you fall?');
    await wearer.tap("I'm OK");
    await wearer.sees('Band simulator');
    await wearer.tap(/Fall, then press/);
    await wearer.sees('Did you fall?');
    await wearer.page.waitForTimeout(4000);
    await wearer.sees('Band simulator');
    assert.equal(wearer.sms.length, before);
  });

  await check('a lost band warns the wearer and the caregiver', async () => {
    await wearer.tap(/Walk out of range/);
    await back(wearer);
    await wearer.sees(/Can't reach/);
    await shot(wearer, 'band-lost');
    await carer.tab(/Status/);
    await carer.sees(/Band out of reach/);
    await shot(carer, 'caregiver-band-lost');
    await wearer.tap('Simulator');
    await wearer.tap(/Come back in range/);
    await back(wearer);
    await wearer.sees(/Monitoring for falls/);
    await carer.sees(/Monitoring for falls/);
  });

  await check('the wearer removes the caregiver, who loses access at once', async () => {
    await wearer.tap('Settings');
    await shot(wearer, 'settings');
    await wearer.tap(/Share with a caregiver/);
    await wearer.tap('Remove');
    await wearer.sees(/Remove Kiran\?/);
    await wearer.page.getByRole('button', { name: 'Remove' }).last().click();
    await wearer.sees('Nobody yet.');
    await carer.sees(/Link with the person/);
  });

  await check('light theme', async () => {
    await carer.tab(/Settings/);
    await carer.tap('Light');
    await shot(carer, 'caregiver-settings-light');
  });

  await check('the caregiver deletes their account', async () => {
    await carer.tap(/Delete account/);
    await carer.type('Your password', 'wrong-password-1');
    await carer.tap('Delete');
    await carer.sees(/Incorrect email or password/);
    await carer.type('Your password', 'step-1-secure!');
    await carer.tap('Delete');
    await carer.sees('Sign in to see the people you look after.');
    await carer.type('Email', 'kiran@example.com');
    await carer.type('Password', 'step-1-secure!');
    await carer.tap('Sign in');
    await carer.sees(/Incorrect email or password/);
  });

  assert.deepEqual([...wearer.errors, ...carer.errors], [], 'no errors in the app');
  console.log(`\nAll ${results.length} checks passed.`);
} catch (error) {
  console.log(`not ok ${results.length + 1} - ${error.message}`);
  await wearer.page.screenshot({ path: '/tmp/fail-wearer.png' });
  await carer.page.screenshot({ path: '/tmp/fail-caregiver.png' });
  console.log([...wearer.errors, ...carer.errors].slice(0, 5));
  process.exitCode = 1;
} finally {
  await browser.close();
}
