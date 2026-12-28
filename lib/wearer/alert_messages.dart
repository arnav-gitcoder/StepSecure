import 'phone_services.dart';

enum AlarmKind {
  fall('fall'),
  sos('sos');

  const AlarmKind(this.code);
  final String code;
}

/// The exact words sent to emergency contacts.
///
/// Rules: say who, what and where; never say that help is coming, that the
/// person is hurt, or anything else the app can't know. Plain ASCII only: one
/// special character more than doubles the number of SMS parts.
class AlertMessages {
  AlertMessages._();

  static String _who(String name) {
    final ascii = name.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
    return ascii.isEmpty ? 'The StepSecure wearer' : ascii;
  }

  static String alert(
    AlarmKind kind,
    String wearerName, {
    PhoneLocation? location,
    Duration age = Duration.zero,
    DateTime? now,
  }) {
    final who = _who(wearerName);
    final ago = age.inMinutes >= 1 ? ' about ${age.inMinutes} min ago' : '';
    final what = switch (kind) {
      AlarmKind.fall => '$who may have fallen$ago and has not cancelled the '
          'alarm.',
      AlarmKind.sos => '$who pressed the SOS button$ago and needs help.',
    };
    return 'EMERGENCY - StepSecure\n$what\n${_where(location, now)}\n'
        'Please call them now.';
  }

  static String _where(PhoneLocation? location, DateTime? now) {
    if (location == null) return 'Location: not available.';
    final accuracy = location.accuracyMeters;
    final near = accuracy == null ? '' : ' (within ${accuracy.round()} m)';
    final taken = location.takenAt;
    final minutes = taken == null
        ? 0
        : (now ?? DateTime.now()).difference(taken).inMinutes;
    final old = minutes >= 2 ? ', $minutes min old' : '';
    return 'Location$old: ${location.mapsLink}$near';
  }

  static String falseAlarm(String wearerName) =>
      'StepSecure: FALSE ALARM. ${_who(wearerName)} cancelled the last alert '
      'and says they are OK.';

  static String test(String wearerName, {PhoneLocation? location}) =>
      'StepSecure TEST - no action needed. You are an emergency contact for '
      '${_who(wearerName)}. ${_where(location, null)}';
}
