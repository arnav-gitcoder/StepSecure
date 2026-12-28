import 'dart:typed_data';

/// Bluetooth contract between the StepSecure band and the wearer's phone.
///
/// This file and `docs/band-protocol.md` describe the same thing. Change both,
/// and bump [version], if the format changes.
class BandProtocol {
  BandProtocol._();

  static const int version = 1;

  /// Name the band advertises. Kept from the original prototype.
  static const String deviceName = 'Aura Band';

  static const String service = '8e7f0001-5374-6570-5365-637572653031';
  static const String eventChar = '8e7f0002-5374-6570-5365-637572653031';
  static const String statusChar = '8e7f0003-5374-6570-5365-637572653031';
  static const String commandChar = '8e7f0004-5374-6570-5365-637572653031';

  /// How long the wearer has to cancel a detected fall.
  static const int cancelWindowSeconds = 10;
}

enum BandEventType {
  none(0),

  /// A fall was detected. The cancel window has started on the band.
  fallDetected(1),

  /// The cancel window ended without a cancel.
  fallConfirmed(2),

  /// The wearer held the button.
  sos(3),

  /// The wearer pressed the button to cancel.
  cancelled(4);

  const BandEventType(this.code);
  final int code;

  static BandEventType? fromCode(int code) {
    for (final t in values) {
      if (t.code == code) return t;
    }
    return null;
  }
}

/// One event, 4 bytes: version, type, sequence, age.
class BandEvent {
  const BandEvent({
    required this.type,
    required this.sequence,
    this.ageSeconds = 0,
  });

  final BandEventType type;

  /// Goes up by one per event and wraps at 255. The band keeps its last event
  /// readable, so after a reconnect the phone can tell whether it missed one.
  final int sequence;

  /// Seconds since the event happened, capped at 255.
  final int ageSeconds;

  /// Null for anything that isn't a valid event. A malformed packet must never
  /// raise or cancel an alarm.
  static BandEvent? parse(List<int> bytes) {
    if (bytes.length < 4 || bytes[0] != BandProtocol.version) return null;
    final type = BandEventType.fromCode(bytes[1]);
    if (type == null) return null;
    return BandEvent(type: type, sequence: bytes[2], ageSeconds: bytes[3]);
  }

  Uint8List encode() => Uint8List.fromList(
        [BandProtocol.version, type.code, sequence & 0xff, ageSeconds & 0xff],
      );
}

/// Sent about once a second, 9 bytes: version, flags, peak acceleration in
/// hundredths of a g (uint16), uptime in seconds (uint32), battery percent.
/// Multi-byte numbers are little-endian.
class BandStatus {
  const BandStatus({
    required this.sensorOk,
    required this.monitoring,
    required this.alarmActive,
    required this.accelerationG,
    required this.uptime,
    this.batteryPercent,
  });

  static const int _sensorOk = 1;
  static const int _monitoring = 2;
  static const int _alarm = 4;

  final bool sensorOk;
  final bool monitoring;
  final bool alarmActive;
  final double accelerationG;
  final Duration uptime;

  /// Null when the band can't measure its battery.
  final int? batteryPercent;

  static BandStatus? parse(List<int> bytes) {
    if (bytes.length < 9 || bytes[0] != BandProtocol.version) return null;
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    final flags = bytes[1];
    final battery = bytes[8];
    return BandStatus(
      sensorOk: flags & _sensorOk != 0,
      monitoring: flags & _monitoring != 0,
      alarmActive: flags & _alarm != 0,
      accelerationG: data.getUint16(2, Endian.little) / 100,
      uptime: Duration(seconds: data.getUint32(4, Endian.little)),
      batteryPercent: battery <= 100 ? battery : null,
    );
  }

  Uint8List encode() {
    final data = ByteData(9)
      ..setUint8(0, BandProtocol.version)
      ..setUint8(
        1,
        (sensorOk ? _sensorOk : 0) |
            (monitoring ? _monitoring : 0) |
            (alarmActive ? _alarm : 0),
      )
      ..setUint16(2, (accelerationG * 100).round().clamp(0, 65535),
          Endian.little)
      ..setUint32(4, uptime.inSeconds, Endian.little)
      ..setUint8(8, batteryPercent ?? 255);
    return data.buffer.asUint8List();
  }
}

enum BandCommand {
  /// Beep and vibrate so the band can be found.
  find(1),

  /// Stop the alarm: the wearer cancelled on the phone.
  stopAlarm(2),

  /// Tell the wearer, with a short pattern, that people have been alerted.
  helpNotified(3);

  const BandCommand(this.code);
  final int code;

  Uint8List encode() => Uint8List.fromList([BandProtocol.version, code]);
}
