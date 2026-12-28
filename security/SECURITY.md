# Security and privacy

StepSecure handles data about people who may be vulnerable: when they fell, who looks after them, and whether anyone is watching right now. A false alert causes panic. A hidden one can cost a life.

## What is stored, and where

| Data | Where | Who can read it |
|---|---|---|
| Name, contacts, band, settings, activity | Wearer's phone. Not included in phone backups | Whoever can unlock the phone |
| Location | Not stored. Read during an alert or a test SMS | The contacts who get the SMS |
| Motion data | Never leaves the band, apart from a live peak value shown on the phone | Nobody |
| Wearer's name, band state, battery, last report | Firestore, only after the wearer links a caregiver | Wearer, linked caregivers |
| Alerts: type, time, state, who acknowledged | Firestore, same | Wearer, linked caregivers |
| Emergency contacts | Firestore, same | Wearer, linked caregivers |
| Email, name, push tokens | Firebase | Their owner |

## Who can do what

The rules in `firestore.rules` enforce this, not the app. Anyone can take the Firebase settings out of the app and call the database directly, so the rules assume that they will.

| Threat | Answer |
|---|---|
| Reading someone else's data | Only the wearer and caregivers they linked. Everything else is refused |
| Linking without permission | Needs a random 8-character code from the wearer. It works once, for 15 minutes, and can't be listed |
| Fake alerts | Only the wearer's own account can raise one |
| Hiding an alert | Alerts can't be deleted. Only two changes are possible: a caregiver acknowledges, or the wearer calls it a false alarm |
| Faking who responded, or when | The name must belong to the signed-in caregiver's account id, and the time is the server's |
| Access after a breakup or a job change | Either side can end the link, and access stops at once |
| Unverified email | Refused by the rules and the service |
| Abuse of push | The service only pushes the caller's own alerts, each state once, at most 40 an hour |
| Reading a push on a locked phone | It shows only the wearer's first name and the kind of alert |
| Deleting an account from a borrowed phone | Needs the password or Google sign-in again |
| Damaged or fake band messages | Ignored. They can't raise or cancel an alarm |

## Before production

1. **Legal advice.** Falls can count as health information. In India, the Digital Personal Data Protection Act applies. Emergency contacts are people who never agreed to anything: the wearer should ask them, and the test SMS tells them.
2. **Consent.** If someone else sets the phone up, the wearer must know and agree. This app could be misused to watch over a person against their will.
3. **Privacy policy.** Google Play and Firebase require one. It isn't written.
4. **How long to keep alerts.** They stay until the account is deleted. Decide on a limit.
5. **App Check is off**, and the API keys aren't limited to this app. See [Deployment](../docs/deployment.md#6-afterwards).
6. **`google-services.json` also lists another app** from the same Firebase project. Download a fresh file, or remove that app from the project if nobody uses it.
7. **Bluetooth** is only as safe as the firmware makes it. Require bonding.
8. **Service account key.** Limit who has it, and replace it if it is ever shared.
9. **Firestore has no limit on the number of documents** a signed-in person can create in their own space. Set a budget alert.

The Firebase API keys in the code are identifiers, not secrets. The service account key is a secret and isn't in this project.

## Found a problem?

Don't open a public issue with details. Contact the project's owners directly.
