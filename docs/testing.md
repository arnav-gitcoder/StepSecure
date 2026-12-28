# Testing

## Results, 28 December 2026

| What | Checks | Result |
|---|---|---|
| App: alarm rules, band messages, storage, layouts, accessibility | 68 | All pass |
| Firestore rules, on Google's emulator | 28 | All pass |
| Service: push and account deletion, on the emulator with a stand-in for Google's push server | 13 | All pass |
| Whole product: two browsers as wearer and caregiver, simulated band | 14 | All pass |
| Caregiver layouts in a browser | 5 screen sizes | All pass |
| Static analysis | whole app | No issues |
| Android release build | | Builds |

The layout tests draw all 12 wearer screens on five screen sizes, with normal and double-size text, in both themes, and fail if anything overflows. The caregiver screens were checked on five sizes from a small phone to a desktop, with normal text in the dark theme only.

The 14 checks of the whole product: set-up without an account, everything kept after a restart, demo sends nothing, SOS needs a hold, account and code, wrong code refused and right one accepted, a fall reaches contacts and caregiver, acknowledging, false alarm, a fall cancelled in time, a lost band, removing a caregiver, light theme, account deletion.

## Not verified

These need a phone, a band or live accounts, and are still to be tested.

- A real band. Its firmware uses another format so far
- Real SMS and calls
- The alarm over the lock screen, and its sound and vibration
- Monitoring with the app closed, overnight, and after a restart
- Real push notifications, and Google sign-in
- The real Firebase project and a hosted service
- Any iPhone. iOS is not supported: it doesn't let an app send SMS by itself

## Before anyone relies on it

Do these on the phone that will be used, with contacts who know it is a test.

1. Send a test SMS from Settings. Check that it arrives and the map link is right.
2. Hold SOS. Check that every contact gets the SMS, then cancel and check the false alarm SMS.
3. Lock the phone, close the app, wait an hour, then trigger a fall. The alarm must sound and show.
4. Do the same after a night, and after restarting the phone without opening the app.
5. Walk out of range and back. The app must warn, then reconnect by itself. Trigger a fall while out of range and check that it is reported on return.
6. Turn on airplane mode and hold SOS. The app must say that nobody was reached.
7. On the caregiver's phone, with the app closed, check that the push arrives, and how fast.
8. Wear the band for several normal days and count the false alarms.
9. Let the wearer try to cancel an alarm in 10 seconds, without help.

Never test falls with someone who could be hurt.

## Run the tests

```sh
flutter analyze && flutter test                # app
cd security && npm install && npm test         # rules (needs Java 21)
cd backend && npm install && npm test          # service (needs Java 21)
```

For the two-phone test, first start everything as in [Setup](setup.md#run-everything-on-your-computer). Then:

```sh
cd e2e && npm install && npx playwright install chromium
npm test                          # add SHOTS=some/folder to save screenshots
node caregiver-layouts.mjs
```

If a test hangs behind a company proxy, unset `HTTP_PROXY` and `HTTPS_PROXY`. The emulators are on your own computer.

GitHub runs the app, rules and service tests on every pull request (`.github/workflows/tests.yml`).
