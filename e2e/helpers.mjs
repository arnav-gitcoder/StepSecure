// Shared by the browser tests. Flutter draws on a canvas, so the tests use
// its accessibility tree: what a screen reader can find, they can find.
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
export const { chromium } = require(process.env.PLAYWRIGHT ?? 'playwright');

export const APP = process.env.APP_URL ?? 'http://127.0.0.1:8088';
export const AUTH = 'http://127.0.0.1:9099';
export const DB = 'http://127.0.0.1:8080';
export const PROJECT = 'demo-stepsecure';
const SLOW = { timeout: 10000 };

/** One person with their own phone. */
export class Phone {
  static async open(browser, name, { width = 390, height = 844, ...options } = {}) {
    const context = await browser.newContext({
      viewport: { width, height }, deviceScaleFactor: 2, ...options,
    });
    // Where Google's script server can't be reached, use the same files from
    // the `firebase` npm package.
    if (process.env.FIREBASE_JS) {
      await context.route('https://www.gstatic.com/firebasejs/**', (route) => {
        const file = new URL(route.request().url()).pathname.split('/').pop();
        return route.fulfill({
          path: `${process.env.FIREBASE_JS}/${file}`, contentType: 'text/javascript',
          headers: { 'access-control-allow-origin': '*' },
        });
      });
    }
    const phone = new Phone();
    phone.name = name;
    phone.context = context;
    phone.page = await context.newPage();
    phone.errors = [];
    phone.log = [];
    phone.page.on('console', (m) => {
      phone.log.push(m.text());
      if (/EXCEPTION|overflowed|Another exception/.test(m.text())) phone.errors.push(m.text());
    });
    phone.page.on('pageerror', (e) => phone.errors.push(String(e)));
    await phone.load();
    return phone;
  }

  async load() {
    await this.page.goto(APP);
    await this.page.locator('flt-semantics-placeholder').dispatchEvent('click', undefined, SLOW);
  }

  /** Messages that a real phone would have sent. */
  get sms() {
    return this.log.filter((l) => l.startsWith('PREVIEW SMS'));
  }

  button(name) {
    return this.page.getByRole('button', { name }).first();
  }

  async tap(name) {
    await this.button(name).click(SLOW);
  }

  async tab(name) {
    await this.page.getByRole('tab', { name }).first().click(SLOW);
  }

  async type(label, value) {
    const box = this.page.getByLabel(label, { exact: true }).first();
    await box.click(SLOW);
    await box.fill(value);
  }

  text(what) {
    return this.page.getByText(what).or(this.page.getByLabel(what)).first();
  }

  async sees(what, timeout = 15000) {
    try {
      await this.text(what).waitFor({ state: 'attached', timeout });
    } catch {
      throw new Error(`${this.name} doesn't see ${what}. On screen:\n${await this.screenText()}`);
    }
  }

  async screenText() {
    return this.page.evaluate(() => {
      const root = document.querySelector('flt-semantics-host');
      return [...root.querySelectorAll('[aria-label], span')]
        .map((e) => e.getAttribute('aria-label') ?? e.textContent).filter(Boolean).join(' | ');
    });
  }

  async shot(file) {
    await this.page.addStyleTag({ content: '.firebase-emulator-warning{display:none}' });
    await this.page.waitForTimeout(450); // let animations finish
    await this.page.screenshot({ path: file });
  }

  async hold(name, ms) {
    const box = await this.button(name).boundingBox();
    await this.page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
    await this.page.mouse.down();
    await this.page.waitForTimeout(ms);
    await this.page.mouse.up();
  }
}

/** Opens the link from the verification email, which the emulator keeps. */
export async function verifyEmail(email) {
  const res = await fetch(`${AUTH}/emulator/v1/projects/${PROJECT}/oobCodes`);
  const { oobCodes } = await res.json();
  const code = oobCodes.filter((c) => c.email === email && c.requestType === 'VERIFY_EMAIL').at(-1);
  await fetch(code.oobLink);
}

export async function clearCloud() {
  await fetch(`${AUTH}/emulator/v1/projects/${PROJECT}/accounts`, { method: 'DELETE' });
  await fetch(`${DB}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, { method: 'DELETE' });
}
