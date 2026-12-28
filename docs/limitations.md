# Limitations

## Must be solved before real use

1. **The band and the app don't speak the same format yet.** Adapt the app to the band's firmware, or the firmware to [the protocol](band-protocol.md).
2. **Nothing has been tried on real hardware.** See [what is not verified](testing.md#not-verified).
3. **The live Firebase project** needs the new rules, sign-in methods and the service. See [Deployment](deployment.md).
4. **The package name** `com.example.stepsecure_app` can't be used on Google Play.

## By design

- The wearer's phone must be charged, near the band and have signal and SMS credit. SMS can be delayed or fail, and "sent" means that the network accepted it, not that anyone has read it.
- Messages use the wearer's own SIM and cost what their plan charges.
- Android asks before a phone sends many SMS in a short time, so keep the contact list short.
- After a restart, location may be missing from alerts until the app has been opened once.
- Force-stopping the app stops monitoring until it is opened again.
- Without internet, caregivers get the alert when the phone is back online. The SMS doesn't wait for it.
- Alerts can't be deleted one by one, so that history can't be hidden. Deleting the account removes them.
- English only.

## Left out

- **Prefall warnings.** The model on the band has only two classes: normal and fall.
- **Live sensor graphs.** They would send movement data online for no safety benefit.
- **Emergency services.** An automatic call needs agreements and far fewer false alarms than a prototype can promise.
