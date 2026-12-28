import '../utils/date_time_helper.dart';

enum BandHealth {
  monitoring,
  problem,

  /// The wearer's phone hasn't reported for a while.
  silent,
  unknown,
}

/// What a caregiver can see about a wearer: `wearers/{id}`.
class WearerStatus {
  const WearerStatus({
    required this.id,
    required this.name,
    this.lastSeen,
    this.band,
    this.batteryPercent,
  });

  /// The wearer's phone reports every 5 minutes. After three missed reports
  /// the caregiver is told, instead of being shown an old "all fine".
  static const Duration reportEvery = Duration(minutes: 5);
  static const Duration silentAfter = Duration(minutes: 16);

  final String id;
  final String name;
  final DateTime? lastSeen;

  /// A `Protection` name written by the wearer's phone, such as "ok".
  final String? band;
  final int? batteryPercent;

  BandHealth healthAt(DateTime now) {
    if (lastSeen == null || band == null) return BandHealth.unknown;
    // Switched off on purpose, so silence is expected.
    if (band == 'stopped') return BandHealth.problem;
    if (now.difference(lastSeen!) > silentAfter) return BandHealth.silent;
    return band == 'ok' ? BandHealth.monitoring : BandHealth.problem;
  }

  String describe(DateTime now) => switch (healthAt(now)) {
        BandHealth.monitoring => 'Monitoring for falls',
        BandHealth.silent => 'No report from the phone. '
            'Falls may not be reaching you.',
        BandHealth.unknown => 'No report from the phone yet',
        BandHealth.problem => switch (band) {
            'noBand' => 'No band connected',
            'connecting' => 'Connecting to the band',
            'bandLost' => 'Band out of reach. Falls are not being detected.',
            'bluetoothOff' =>
              'Bluetooth is off. Falls are not being detected.',
            'permissionNeeded' => 'The phone is missing a permission',
            'sensorFault' =>
              'Band sensor fault. Falls are not being detected.',
            'stopped' => 'Monitoring is switched off',
            _ => 'The band needs attention',
          },
      };

  factory WearerStatus.fromMap(String id, Map<String, dynamic> map) {
    final battery = map['battery'];
    return WearerStatus(
      id: id,
      name: (map['name'] as String?)?.trim() ?? '',
      lastSeen: DateTimeHelper.parse(map['lastSeen']),
      band: map['band'] as String?,
      batteryPercent: battery is num ? battery.toInt() : null,
    );
  }
}
