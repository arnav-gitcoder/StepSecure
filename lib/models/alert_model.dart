import '../utils/date_time_helper.dart';

/// Where an alert stands. Anything unrecognised counts as [pending], so an
/// alert never silently looks handled.
enum AlertStatus {
  pending,

  /// A caregiver has said they are dealing with it.
  acknowledged,

  /// The wearer cancelled it after it was sent.
  cancelled;

  static AlertStatus parse(Object? value) => switch (value) {
        'acknowledged' => acknowledged,
        'cancelled' => cancelled,
        _ => pending,
      };
}

enum AlertType {
  fall,
  sos,
  unknown;

  static AlertType parse(Object? value) => switch (value) {
        'fall' => fall,
        'sos' => sos,
        _ => unknown,
      };
}

/// One fall or SOS, as stored at `wearers/{wearerId}/alerts/{id}`.
class AlertModel {
  const AlertModel({
    required this.id,
    required this.wearerId,
    required this.type,
    required this.status,
    this.time,
    this.contactsReached,
    this.contactsTotal,
    this.acknowledgedBy,
    this.acknowledgedAt,
    this.cancelledAt,
  });

  final String id;
  final String wearerId;
  final AlertType type;
  final AlertStatus status;

  /// When it happened, by the wearer's phone. Null if unreadable.
  final DateTime? time;

  /// How many emergency contacts the SMS reached. Null until the phone has
  /// finished sending and reported it.
  final int? contactsReached;
  final int? contactsTotal;

  /// Name of the caregiver who acknowledged it.
  final String? acknowledgedBy;
  final DateTime? acknowledgedAt;
  final DateTime? cancelledAt;

  bool get needsAttention => status == AlertStatus.pending;

  String get title => switch (type) {
        AlertType.fall => 'Fall detected',
        AlertType.sos => 'SOS',
        AlertType.unknown => 'Alert',
      };

  String get statusLabel => switch (status) {
        AlertStatus.pending => 'Needs attention',
        AlertStatus.acknowledged => 'Acknowledged',
        AlertStatus.cancelled => 'False alarm',
      };

  /// What we know about the SMS, and nothing more.
  String get smsLabel {
    final reached = contactsReached;
    final total = contactsTotal;
    if (reached == null || total == null) return 'SMS: no result reported yet';
    if (total == 0) return 'SMS: the wearer has no emergency contacts';
    return 'SMS sent to $reached of $total emergency contacts';
  }

  /// Never throws on missing or odd fields.
  factory AlertModel.fromMap(
    Map<String, dynamic> map, {
    required String id,
    required String wearerId,
  }) {
    final by = map['acknowledgedByName'];
    final reached = map['contactsReached'];
    final total = map['contactsTotal'];
    return AlertModel(
      id: id,
      wearerId: wearerId,
      type: AlertType.parse(map['type']),
      status: AlertStatus.parse(map['status']),
      time: DateTimeHelper.parse(map['time']),
      contactsReached: reached is num ? reached.toInt() : null,
      contactsTotal: total is num ? total.toInt() : null,
      acknowledgedBy: by is String && by.trim().isNotEmpty ? by.trim() : null,
      acknowledgedAt: DateTimeHelper.parse(map['acknowledgedAt']),
      cancelledAt: DateTimeHelper.parse(map['cancelledAt']),
    );
  }
}
