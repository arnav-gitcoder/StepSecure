import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepsecure_app/models/emergency_contact.dart';
import 'package:stepsecure_app/wearer/activity_log.dart';
import 'package:stepsecure_app/wearer/alarm_controller.dart';
import 'package:stepsecure_app/wearer/alert_messages.dart';
import 'package:stepsecure_app/wearer/band/band_protocol.dart';
import 'package:stepsecure_app/wearer/phone_services.dart';
import 'package:stepsecure_app/wearer/wearer_store.dart';

/// A phone whose SMS can be made to fail, per number.
class FakePhone extends PreviewPhoneServices {
  final Set<String> failing = {};
  bool hasLocation = true;
  PhonePermissions allowed = const PhonePermissions.all();
  final List<String> background = [];
  Duration smsTime = const Duration(milliseconds: 500);

  @override
  Future<bool> sendSms(String number, String text) async {
    await Future<void>.delayed(smsTime);
    if (failing.contains(number)) return false;
    messages.add((number: number, text: text));
    return true;
  }

  @override
  Future<PhoneLocation?> locate({
    Duration timeout = const Duration(seconds: 8),
  }) async =>
      hasLocation ? super.locate(timeout: timeout) : null;

  @override
  Future<PhonePermissions> permissions() async => allowed;

  @override
  Future<void> updateBackground(String status, {bool warning = false}) async =>
      background.add('${warning ? '!' : ''}$status');

  List<String> get numbers => [for (final m in messages) m.number];
}

class FakeReporter implements AlertReporter {
  final List<String> calls = [];
  @override
  bool hasCaregivers = false;
  @override
  void alertRaised(String alertId, AlarmKind kind, DateTime time) =>
      calls.add('raised ${kind.code}');
  @override
  void smsFinished(String alertId, int reached, int total) =>
      calls.add('sms $reached/$total');
  @override
  void alertCancelled(String alertId) => calls.add('cancelled');
}

const ravi = '+919800000001';
const meera = '+919800000002';

/// An alarm controller with everything around it faked.
class AlarmRig {
  AlarmRig(SharedPreferences prefs, {bool contacts = true})
      : store = WearerStore(prefs),
        log = ActivityLog(prefs) {
    store.wearerName = 'Asha';
    if (contacts) {
      store
        ..saveContact(const EmergencyContact(
            id: '', name: 'Ravi', phone: ravi, relation: 'Son'))
        ..saveContact(const EmergencyContact(
            id: '', name: 'Meera', phone: meera, relation: ''));
    }
    alarm = AlarmController(
      phone: phone,
      store: store,
      log: log,
      reporter: reporter,
      sendToBand: (c) async {
        toBand.add(c);
        return true;
      },
    );
  }

  final phone = FakePhone();
  final reporter = FakeReporter();
  final List<BandCommand> toBand = [];
  final WearerStore store;
  final ActivityLog log;
  late final AlarmController alarm;

  void band(BandEventType type, {int age = 0, int sequence = 1}) =>
      alarm.onBandEvent(
          BandEvent(type: type, sequence: sequence, ageSeconds: age));
}
