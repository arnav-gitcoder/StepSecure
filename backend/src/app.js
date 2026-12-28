import { notifyCaregivers } from './notify.js';
import { deleteAccount } from './delete-account.js';
import { HttpError } from './http-error.js';

const RECENT_SIGN_IN_SECONDS = 5 * 60;

/**
 * The whole service as one request handler. Everything it talks to is passed
 * in, so the tests can use the Firebase emulators and a fake messenger.
 *
 * Every route except /healthz needs a Firebase ID token, and acts only on the
 * account that the token belongs to.
 */
export function createApp({ auth, db, messaging, allowedOrigin = '', log = console }) {
  const routes = [
    {
      method: 'POST',
      path: /^\/v1\/alerts\/([a-z0-9-]{1,64})\/notify$/,
      run: (user, [alertId]) => {
        if (!user.email_verified) throw new HttpError(403, 'email-not-verified');
        return notifyCaregivers({ db, messaging, wearerId: user.uid, alertId });
      },
    },
    {
      method: 'POST',
      path: /^\/v1\/account\/delete$/,
      run: (user) => {
        const age = Date.now() / 1000 - user.auth_time;
        if (age > RECENT_SIGN_IN_SECONDS) throw new HttpError(401, 'recent-sign-in-needed');
        return deleteAccount({ auth, db, uid: user.uid });
      },
    },
  ];

  async function signedInUser(req) {
    const [scheme, token] = (req.headers.authorization ?? '').split(' ');
    if (scheme?.toLowerCase() !== 'bearer' || !token) throw new HttpError(401, 'sign-in-needed');
    try {
      return await auth.verifyIdToken(token);
    } catch {
      throw new HttpError(401, 'sign-in-needed');
    }
  }

  return async function handle(req, res) {
    const send = (status, body) => {
      res.statusCode = status;
      res.setHeader('content-type', 'application/json');
      res.setHeader('cache-control', 'no-store');
      res.end(JSON.stringify(body));
    };
    // The Android app doesn't need this. It is for the browser version.
    if (allowedOrigin && req.headers.origin === allowedOrigin) {
      res.setHeader('access-control-allow-origin', allowedOrigin);
      res.setHeader('vary', 'origin');
      res.setHeader('access-control-allow-headers', 'authorization, content-type');
    }
    const path = (req.url ?? '/').split('?')[0];
    if (req.method === 'OPTIONS') return send(200, {});
    if (path === '/healthz') return send(200, { ok: true });

    try {
      const matching = routes.map((r) => ({ r, m: r.path.exec(path) })).filter((x) => x.m);
      if (matching.length === 0) throw new HttpError(404, 'not-found');
      const found = matching.find((x) => x.r.method === req.method);
      if (!found) throw new HttpError(405, 'method-not-allowed');
      const user = await signedInUser(req);
      return send(200, await found.r.run(user, found.m.slice(1)));
    } catch (error) {
      if (error instanceof HttpError) return send(error.status, { error: error.code });
      // No ids, names or tokens in the log.
      log.error(`Request failed: ${error?.code ?? error?.name ?? 'unknown'}`);
      return send(500, { error: 'internal' });
    }
  };
}
