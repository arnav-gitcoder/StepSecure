# Deployment

Do these in order. Steps 1 to 4 are enough for a private trial. Don't give the app to anyone who depends on it before the checks in [Testing](testing.md#before-anyone-relies-on-it) pass.

## 1. Firebase

The app is set up for the project `step-c1e59`. To use your own, create a project and run `flutterfire configure`, which rewrites `lib/firebase_options.dart` and `android/app/google-services.json`.

In the [Firebase console](https://console.firebase.google.com):

1. **Authentication, Sign-in method**: turn on Email/Password and Google.
2. **Authentication, Settings**: set a password policy, and turn on email enumeration protection.
3. **Firestore**: create the database if there is none. For users in India, `asia-south1` is nearest. The region can't be changed later.
4. **Project settings, your Android app**: add the SHA-1 of the key that signs the app. Google sign-in fails without it. `cd android && ./gradlew signingReport` shows it (run `flutter build apk` once first if `gradlew` is missing).

Then publish the rules. **This replaces the rules that are live now**, and the first version of the app stops working with them. Look at the current rules in the console first if you still need them.

```sh
cd security && npm install && npm test && cd ..
security/node_modules/.bin/firebase login
security/node_modules/.bin/firebase deploy --only firestore:rules --project step-c1e59
```

## 2. The service

It sends push notifications and deletes accounts. It runs on any host for Node.js 22 or later. Choose one that is always ready: some free plans put a service to sleep, and an alert would then wait for it to wake up.

| Setting | Value |
|---|---|
| `FIREBASE_SERVICE_ACCOUNT` | The whole service account file, as one line of JSON. Firebase console, Project settings, Service accounts, Generate new private key |
| `ALLOWED_ORIGIN` | Only if you host the browser version: its address |
| `PORT` | Only for a normal server. Default 8790 |

The service account key can read and change everything in the project. Store it only as a secret at the host. Never put it in the app, in Git or in a chat.

**On Vercel**: create a project with `backend` as its root directory, add the setting above as a sensitive environment variable, and deploy. `vercel.json` is included. Turn off deployment protection for the production address, or phones can't reach it.

**On any other host**: `cd backend && npm ci --omit=dev && npm start`, behind HTTPS.

Check it:

```sh
curl https://YOUR-SERVICE/healthz                      # {"ok":true}
curl -X POST https://YOUR-SERVICE/v1/account/delete    # {"error":"sign-in-needed"}
```

If the second one says `not-found`, the host is changing the path before the service sees it.

## 3. A signing key

Make one key and keep it safe. If you lose it, phones that have the app can't be updated.

```sh
keytool -genkey -v -keystore stepsecure.jks -keyalg RSA -keysize 2048 -validity 10000 -alias stepsecure
```

Create `android/key.properties`. Git ignores it.

```
storeFile=/full/path/to/stepsecure.jks
storePassword=...
keyAlias=stepsecure
keyPassword=...
```

Without this file, the build is signed with a debug key. That is fine for a trial and not for anything else.

## 4. Build and install

```sh
flutter build apk --release --dart-define=SERVICE_URL=https://YOUR-SERVICE
```

The file is `build/app/outputs/flutter-apk/app-release.apk`. Send it to the phone, open it, and allow installing from that source. On Android 13 and later, SMS permission may be blocked for apps installed this way. If so, open Settings, Apps, StepSecure, the three-dot menu, **Allow restricted settings**.

A build signed with another key can't be installed over the old one. Uninstall the old one first, which also erases its data on that phone.

## 5. Google Play, if you want it

- Google Play refuses package names that start with `com.example`. Choose your own, change `applicationId` in `android/app/build.gradle.kts`, register it in Firebase and download a new `google-services.json`.
- Google restricts `SEND_SMS`. You must fill in the permissions declaration and ask for the exception for physical safety and emergency alerts. Google can say no.
- You also need to declare the foreground service types, full-screen notifications and background use, publish a privacy policy, and offer account deletion on a web page as well as in the app.
- Build with `flutter build appbundle`.

## 6. Afterwards

- Limit the Firebase API keys to this app in the Google Cloud console, and turn on App Check.
- Set a budget alert.
- Watch the service's log for `Request failed`. It contains no personal data.
- Unused link codes stop working after 15 minutes but stay in `invites`. A time-to-live policy on `expiresAt` clears them. It needs a project with billing.
