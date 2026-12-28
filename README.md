<p align="center"><img src="docs/images/icon.png" width="96" alt=""></p>

# StepSecure

StepSecure helps when someone who may fall is on their own. A band worn at the waist talks to the wearer's Android phone over Bluetooth. If the band detects a fall, or the wearer holds the SOS button, the phone sounds an alarm, texts their emergency contacts with a map link, and alerts linked caregivers in their own app.

It is a safety aid, not a medical device. It never contacts emergency services, and it says so in the app.

<p>
<img src="docs/images/wearer-home.png" width="200" alt="Wearer home: monitoring, SOS button">
<img src="docs/images/fall-countdown.png" width="200" alt="Fall alarm counting down">
<img src="docs/images/caregiver-status.png" width="200" alt="Caregiver status">
<img src="docs/images/caregiver-history.png" width="200" alt="Caregiver history">
</p>

## About the project

StepSecure is a capstone project by a team of four. The band is built on an ESP32-S3 with an MPU6050 motion sensor and runs a small neural network, trained on the SisFall dataset, that tells falls from normal movement. This repository holds the phone app, the database rules and the online service. The band's firmware and model are not here yet.

**Status of 2.0.0:** tested in simulation, not yet with the real band, on a phone or against the live Firebase project. The app defines its own [Bluetooth protocol](docs/band-protocol.md), which still has to be matched with the band's firmware. [Testing](docs/testing.md) lists what was and wasn't checked. Don't rely on it for someone's safety yet.

- [Presentation video](docs/capstone/stepsecure-presentation.mp4) (4:39), with a demonstration of the prototype
- [Project report](docs/capstone/stepsecure-report.pdf) (93 pages)

Both show the band with the first version of the app, which this version replaces. Signatures, phone numbers, peer ratings and location details are masked, and the administrative pages at the end of the report are left out.

## How it works

```
 Band ──Bluetooth──> Wearer's phone ──SMS with location──> Emergency contacts
                          │
                          └──internet──> Firestore ──> Caregiver's app
                          └──internet──> Service ───> Push notification
```

- The SMS path needs no internet and no account.
- The caregiver path is optional and needs an account on both phones.
- Location goes only into the SMS. It is never stored online.

## Quick start

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or later.

```sh
flutter pub get
flutter run          # on an Android phone with USB debugging on
```

No band yet? In debug builds, choose **Use the simulated band** when the app asks for one. It can trigger a fall, an SOS, a lost connection and a broken sensor.

To try the caregiver side without touching a real Firebase project, follow [Run everything on your computer](docs/setup.md#run-everything-on-your-computer).

## What is where

| Folder | Contents |
|---|---|
| `lib/wearer` | Band connection, alarm, SMS, contacts, wearer's screens |
| `lib/caregiver` | Status, alerts, history, linking |
| `lib/account` | Sign-in, registration, email check |
| `lib/cloud` | Firestore, push and service calls |
| `lib/app` | Theme, shared widgets, start-up |
| `android` | SMS sending, background service, lock-screen alarm (Kotlin) |
| `backend` | Small Node service: push notifications and account deletion |
| `security` | Firestore rules, their tests, security notes |
| `test`, `e2e` | App tests, and browser tests of the whole product |
| `docs` | The guides below |

## Guides

- [Features](docs/features.md)
- [Setup](docs/setup.md): run it, build options, permissions
- [Deployment](docs/deployment.md): Firebase, the service, signing, Google Play
- [Band protocol](docs/band-protocol.md): what the firmware must do
- [Testing](docs/testing.md): how to run the tests, results, what is not verified
- [Security and privacy](security/SECURITY.md)
- [Limitations](docs/limitations.md)

## Technology

Flutter and Dart for the app, Kotlin for the Android parts Flutter can't do, Firebase Authentication, Firestore and Cloud Messaging, and Node.js for the service. The font is Atkinson Hyperlegible Next by the Braille Institute, under the SIL Open Font License.
