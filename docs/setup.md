# Setup

## You need

- Flutter 3.50 or later, and Android Studio or the Android command-line tools (SDK 37)
- An Android phone with Android 8 or later. SMS and Bluetooth don't work in most emulators
- For the service and the tests: Node.js 22 or later, and Java 21

```sh
flutter pub get
flutter run
```

## Build options

Pass these with `--dart-define=NAME=value` to `flutter run` or `flutter build`.

| Name | Default | Meaning |
|---|---|---|
| `SERVICE_URL` | empty | Address of the service, without a slash at the end. Without it, push notifications and account deletion are off, and the app says so |
| `COUNTRY_CODE` | `+91` | Added to phone numbers typed without one |
| `SIMULATED_BAND` | `false` | Offers the simulated band in release builds. Leave it off for real users |
| `USE_EMULATORS` | `false` | Uses Firebase on your computer instead of the real project |
| `EMULATOR_HOST` | `localhost` | Your computer's address, as the phone sees it |

## Permissions on the wearer's phone

The app asks for each one with a reason during setup.

| Permission | Why | Without it |
|---|---|---|
| Nearby devices | Connect to the band | No fall detection |
| SMS | Text the emergency contacts | No SMS alerts |
| Location | Put a map link in the SMS. On Android 11 and older, also to find the band | SMS says "Location: not available" |
| Notifications | Show the alarm and the monitoring status | Alarm may not appear over other apps |
| Phone | Call a contact in one tap | Opens the dialler instead |
| Ignore battery saving | Keep monitoring in the background | Android may stop the app |

Some phones, among them Xiaomi, Oppo, Vivo, Realme and Samsung, have their own battery settings that stop background apps. Allow StepSecure to auto-start and to run without limits there too. On a phone with two SIMs, set a default SIM for SMS.

## Run everything on your computer

This uses Firebase's local emulators, so nothing touches a real project.

```sh
# 1. Tools
cd security && npm install && cd ..
cd backend && npm install && cd ..

# 2. The browser version of the app
flutter build web --no-web-resources-cdn \
  --dart-define=USE_EMULATORS=true --dart-define=EMULATOR_HOST=127.0.0.1 \
  --dart-define=SERVICE_URL=http://127.0.0.1:8790

# 3. Serve it (leave running)
cd build/web && python3 -m http.server 8088 --bind 127.0.0.1

# 4. In a second terminal, from the project folder: emulators and service
export PATH="$PATH:$PWD/security/node_modules/.bin"
firebase emulators:exec --project demo-stepsecure --only auth,firestore \
  "cd backend && ALLOWED_ORIGIN=http://127.0.0.1:8088 node src/server.js"
```

Open http://127.0.0.1:8088 in two browser windows, one of them private: one is the wearer, the other the caregiver. The email link for a new account is printed in the second terminal. Emulator data is lost when you stop it.

The browser version is for trying things out. It can't send SMS or run in the background, and it says so on screen.
