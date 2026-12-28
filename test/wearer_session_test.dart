import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepsecure_app/models/emergency_contact.dart';
import 'package:stepsecure_app/wearer/alarm_controller.dart';
import 'package:stepsecure_app/wearer/band/band_link.dart';
import 'package:stepsecure_app/wearer/band/simulated_band_link.dart';
import 'package:stepsecure_app/wearer/phone_services.dart';
import 'package:stepsecure_app/wearer/wearer_session.dart';

import 'support/fakes.dart';

const _band = FoundBand(id: WearerSession.simulatedBandId, name: 'Aura Band');

void main() {
  late SharedPreferences prefs;
  late FakePhone phone;
  late FakeReporter reporter;
  late SimulatedBandLink link;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    phone = FakePhone();
    reporter = FakeReporter();
  });

  WearerSession create() => WearerSession(
        prefs: prefs,
        phone: phone,
        reporter: reporter,
        createLink: ({required simulated}) => link = SimulatedBandLink(),
      );

  /// A session with a contact and a connected band. Stops itself afterwards.
  void connected(String name,
      void Function(FakeAsync time, WearerSession session) body) {
    test(name, () {
      fakeAsync((time) {
        final session = create();
        session.store.saveContact(const EmergencyContact(
            id: '', name: 'Ravi', phone: ravi, relation: ''));
        session.start();
        time.flushMicrotasks();
        session.useBand(_band, session.linkFor(simulated: true));
        time.elapse(const Duration(seconds: 2));
        body(time, session);
        session.stop();
        time.elapse(const Duration(minutes: 5));
      });
    });
  }

  connected('says "all OK" only with a band, a sensor and a contact',
      (time, session) {
    expect(session.protection, Protection.ok);

    link.sensorOk = false;
    time.elapse(const Duration(seconds: 2));
    expect(session.protection, Protection.sensorFault);
    link.sensorOk = true;
    time.elapse(const Duration(seconds: 2));

    final contact = session.store.contacts.single;
    session.store.deleteContact(contact.id);
    expect(session.protection, Protection.nobodyToAlert);
    reporter.hasCaregivers = true;
    expect(session.protection, Protection.ok);
  });

  connected('notices a lost band, and recovers', (time, session) {
    link.goOutOfRange();
    time.flushMicrotasks();
    expect(session.protection, Protection.bandLost);
    expect(session.status, isNull);
    expect(phone.background.last, startsWith("!Can't reach Aura Band"));
    link.comeBack();
    time.elapse(const Duration(seconds: 2));
    expect(session.protection, Protection.ok);
    expect(phone.background.last, 'Monitoring for falls');
  });

  connected('a fall on the band raises the alarm', (time, session) {
    link.fall();
    time.flushMicrotasks();
    expect(session.alarm.phase, AlarmPhase.countdown);
    time.elapse(const Duration(seconds: 13));
    expect(phone.numbers, [ravi]);
  });

  connected('"I\'m OK" on the phone also silences the band', (time, session) {
    link.fall();
    time.elapse(const Duration(seconds: 3));
    session.alarm.cancelFromPhone();
    time.elapse(const Duration(seconds: 20));
    expect(phone.messages, isEmpty);
  });

  connected('two falls in a row are two alarms', (time, session) {
    link.fall();
    time.elapse(const Duration(seconds: 13));
    session.alarm.close();
    time.elapse(const Duration(seconds: 1));
    link.fall();
    time.elapse(const Duration(seconds: 13));
    expect(phone.numbers, [ravi, ravi]);
  });

  test('without SMS permission it asks for attention', () {
    fakeAsync((time) {
      phone.allowed = const PhonePermissions(
        bluetooth: true,
        sms: false,
        location: true,
        notifications: true,
        phone: true,
        unrestrictedBattery: true,
      );
      final session = create()..start();
      time.flushMicrotasks();
      session.useBand(_band, session.linkFor(simulated: true));
      time.elapse(const Duration(seconds: 2));
      expect(session.protection, Protection.permissionNeeded);
      session.stop();
      time.flushMicrotasks();
    });
  });

  test('the band, name and contacts survive a restart', () {
    fakeAsync((time) {
      final first = create()..start();
      first.store
        ..wearerName = ' Asha '
        ..saveContact(const EmergencyContact(
            id: '', name: 'Ravi', phone: ravi, relation: 'Son'));
      time.flushMicrotasks();
      first.useBand(_band, first.linkFor(simulated: true));
      time.elapse(const Duration(seconds: 1));
      first.stop();
      time.flushMicrotasks();

      final second = create()..start();
      time.elapse(const Duration(seconds: 2));
      expect(second.store.wearerName, 'Asha');
      expect(second.store.contacts.single.phone, ravi);
      expect(second.protection, Protection.ok);
      expect(second.log.entries, isNotEmpty);
      second.stop();
      time.flushMicrotasks();
    });
  });

  test('forgetting the band stops monitoring', () {
    fakeAsync((time) {
      final session = create()..start();
      time.flushMicrotasks();
      session.useBand(_band, session.linkFor(simulated: true));
      time.elapse(const Duration(seconds: 1));
      session.forgetBand();
      time.flushMicrotasks();
      expect(session.protection, Protection.noBand);
      expect(session.store.bandId, isNull);
      session.stop();
      time.flushMicrotasks();
    });
  });
}
