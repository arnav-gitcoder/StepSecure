# Band protocol, version 1

What the band's firmware must do to work with this app. The band's current firmware uses a different format, so one side still has to be adapted to the other. In the app, only `lib/wearer/band/band_protocol.dart` and `ble_band_link.dart` know the format.

## Advertising

Name `Aura Band`, or the service id below in the advertisement. Either is enough.

## Service `8e7f0001-5374-6570-5365-637572653031`

| Characteristic | Id | Properties |
|---|---|---|
| Event | `8e7f0002-5374-6570-5365-637572653031` | Read, Notify |
| Status | `8e7f0003-5374-6570-5365-637572653031` | Notify |
| Command | `8e7f0004-5374-6570-5365-637572653031` | Write with response |

Every message starts with the version, `1`. The app ignores a message with another version, an unknown type or too few bytes. Numbers of more than one byte are little-endian.

### Event, 4 bytes

| Byte | Meaning |
|---|---|
| 0 | Version |
| 1 | Type |
| 2 | Sequence number. Goes up by one per event and wraps after 255. Start at a random value after power-on |
| 3 | Seconds since the event, at most 255 |

| Type | Name | When |
|---|---|---|
| 0 | None | Nothing has happened since power-on. Only returned when read |
| 1 | Fall detected | The 10 second cancel time starts now |
| 2 | Fall confirmed | Those 10 seconds passed without a cancel |
| 3 | SOS | The wearer held the band's button |
| 4 | Cancelled | The wearer pressed the button to cancel |

Notify each event when it happens. **Keep the latest event readable, with its age counting up.** The app reads it after every reconnect, which is how a fall that happened out of range still raises an alert. The app uses the sequence number to tell a new event from one it has handled.

### Status, 9 bytes, every 1 to 2 seconds

| Bytes | Meaning |
|---|---|
| 0 | Version |
| 1 | Flags: 1 = motion sensor works, 2 = monitoring, 4 = alarm active |
| 2 to 3 | Peak acceleration since the last message, in hundredths of a g |
| 4 to 7 | Seconds since power-on |
| 8 | Battery in percent, or 255 if the band can't measure it |

After 15 seconds without a status, the app says that the band isn't working. Don't set the first two flags unless they are true: they are what makes the app say the wearer is protected.

### Command, 2 bytes

| Bytes | Meaning |
|---|---|
| `1, 1` | Find: beep and vibrate |
| `1, 2` | Stop the alarm. The wearer cancelled on the phone |
| `1, 3` | People have been alerted. Give the wearer a short signal |

## Security

Require an encrypted, bonded connection for all three characteristics. Otherwise anyone nearby could read events or silence the alarm. The app sends nothing secret to the band.

## Example

A fall, fifth event since a random start of 40, two seconds ago: `01 01 2C 02`.

Status with the sensor working and monitoring, 1.02 g, on for an hour, battery 82%: `01 03 66 00 10 0E 00 00 52`.
