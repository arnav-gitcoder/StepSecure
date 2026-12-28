# Features

Everything here is implemented. [Testing](testing.md) says how each part was checked.

## For the wearer

| Feature | Details |
|---|---|
| Works without an account | Name, contacts and band are kept on the phone |
| Guided setup | Name, permissions with a reason for each, first contact, band |
| Band connection | Scan, connect, reconnect by itself, find my band, forget band |
| Status at a glance | One banner says whether the wearer is protected, and what to do if not |
| Fall alarm | 10 seconds to cancel on the phone or the band, with sound and vibration, over the lock screen |
| SOS | Hold for 1.5 seconds, so a touch in a pocket doesn't set it off. Also from the band |
| SMS alerts | To every emergency contact, with a map link, its accuracy and its age. Failed messages are retried after 10, 30 and 60 seconds |
| Optional call | Can also call the first contact once the SMS are out |
| Clear results | Shows who was reached, who wasn't, and lets the wearer call them |
| False alarm | Tells the contacts and the caregivers that the wearer is OK |
| Emergency contacts | Add, edit, reorder, delete, call, and send a test SMS |
| Activity | The last 200 events, kept on the phone |
| Demo alarm | Shows what a fall alarm looks like without contacting anyone |
| Caregivers | Create a one-time code, see who is linked, remove them |
| Background monitoring | Keeps running with the app closed and starts again when the phone restarts |

## For the caregiver

| Feature | Details |
|---|---|
| Account | Email and password with email check, Google sign-in, password reset |
| Link to a wearer | With an 8-character code that works once and for 15 minutes. One caregiver can follow several wearers |
| Status | Monitoring, band out of reach, or no report from the phone. Silence is never shown as "all OK" |
| Alerts | Push notification and live list, with "I'm dealing with this" so everyone knows who responded |
| History | Filter by falls, SOS and false alarms |
| Call | The wearer's emergency contacts, one tap away |
| Leave | Stop following a wearer at any time |

## For both

Dark and light theme, text that scales to double size, screen reader labels, phone to desktop layouts, sign out, account deletion, a page on privacy and limits.

## Not part of this repository

Telling a fall from normal movement happens on the band. The app only acts on what the band reports.
