import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepsecure_app/wearer/alarm_controller.dart';
import 'package:stepsecure_app/wearer/alert_messages.dart';
import 'package:stepsecure_app/wearer/band/band_protocol.dart';

import 'support/fakes.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  /// Runs [body] with a clock that the test moves by hand.
  void timed(String name, void Function(FakeAsync time, AlarmRig rig) body,
      {bool contacts = true}) {
    test(name, () {
      fakeAsync((time) => body(time, AlarmRig(prefs, contacts: contacts)));
    });
  }

  void seconds(FakeAsync time, num s) =>
      time.elapse(Duration(milliseconds: (s * 1000).round()));

  group('fall', () {
    timed('waits 10 seconds, then alerts every contact once', (time, rig) {
      rig.band(BandEventType.fallDetected);
      expect(rig.alarm.phase, AlarmPhase.countdown);
      expect(rig.alarm.secondsLeft, 10);
      expect(rig.phone.alarmOn, isTrue);

      seconds(time, 9.5);
      expect(rig.phone.messages, isEmpty);
      seconds(time, 3);

      expect(rig.phone.numbers, [ravi, meera]);
      expect(rig.alarm.phase, AlarmPhase.sent);
      expect(rig.alarm.reached, 2);
      expect(rig.phone.alarmOn, isFalse);
      expect(rig.phone.messages.first.text, contains('may have fallen'));
      expect(rig.phone.messages.first.text, contains('maps.google.com'));
      expect(rig.reporter.calls, ['raised fall', 'sms 2/2']);
      expect(rig.toBand, contains(BandCommand.helpNotified));
    });

    timed('the band saying "not cancelled" does not send twice', (time, rig) {
      rig.band(BandEventType.fallDetected);
      seconds(time, 10.1);
      rig.band(BandEventType.fallConfirmed, sequence: 2);
      seconds(time, 5);
      expect(rig.phone.numbers, [ravi, meera]);
    });

    timed('cancelled on the phone in time: nobody is told', (time, rig) {
      rig.band(BandEventType.fallDetected);
      seconds(time, 6);
      rig.alarm.cancelFromPhone();
      seconds(time, 60);
      expect(rig.phone.messages, isEmpty);
      expect(rig.reporter.calls, isEmpty);
      expect(rig.toBand, [BandCommand.stopAlarm]);
      expect(rig.alarm.active, isFalse);
      expect(rig.phone.alarmOn, isFalse);
    });

    timed('cancelled on the band in time: nobody is told', (time, rig) {
      rig.band(BandEventType.fallDetected);
      seconds(time, 6);
      rig.band(BandEventType.cancelled, sequence: 2);
      seconds(time, 60);
      expect(rig.phone.messages, isEmpty);
    });

    timed('a phone that connected late continues the countdown', (time, rig) {
      rig.band(BandEventType.fallDetected, age: 7);
      expect(rig.alarm.secondsLeft, 3);
      seconds(time, 3.1);
      expect(rig.alarm.phase, AlarmPhase.sending);
    });

    timed('a fall confirmed while the phone was away is sent with its age',
        (time, rig) {
      rig.band(BandEventType.fallConfirmed, age: 180);
      seconds(time, 3);
      expect(rig.phone.messages.first.text, contains('about 3 min ago'));
    });

    timed('"I need help now" skips the countdown', (time, rig) {
      rig.band(BandEventType.fallDetected);
      seconds(time, 2);
      rig.alarm.sos();
      seconds(time, 3);
      expect(rig.phone.numbers, [ravi, meera]);
      expect(rig.phone.messages.first.text, contains('SOS'));
      seconds(time, 30);
      expect(rig.phone.messages, hasLength(2));
    });
  });

  group('SOS', () {
    timed('goes out at once', (time, rig) {
      rig.alarm.sos();
      expect(rig.alarm.phase, AlarmPhase.sending);
      seconds(time, 2);
      expect(rig.phone.numbers, [ravi, meera]);
      expect(rig.reporter.calls, ['raised sos', 'sms 2/2']);
    });

    timed('pressing it again while sending adds nothing', (time, rig) {
      rig.alarm.sos();
      rig.alarm.sos();
      rig.band(BandEventType.sos);
      seconds(time, 5);
      expect(rig.phone.messages, hasLength(2));
    });

    timed('says so when the location is missing', (time, rig) {
      rig.phone.hasLocation = false;
      rig.alarm.sos();
      seconds(time, 2);
      expect(rig.phone.messages.first.text, contains('Location: not available'));
      expect(rig.alarm.locationFound, isFalse);
    });

    timed('with no contacts it admits that no SMS was sent', contacts: false,
        (time, rig) {
      rig.alarm.sos();
      seconds(time, 2);
      expect(rig.alarm.phase, AlarmPhase.sent);
      expect(rig.alarm.total, 0);
      expect(rig.toBand, isNot(contains(BandCommand.helpNotified)));
      expect(rig.reporter.calls, ['raised sos', 'sms 0/0']);
    });
  });

  group('failed messages', () {
    timed('are tried again, and only for the people they failed for',
        (time, rig) {
      rig.phone.failing.add(meera);
      rig.alarm.sos();
      seconds(time, 3);
      expect(rig.alarm.reached, 1);
      expect(rig.alarm.retrying, isTrue);

      rig.phone.failing.clear();
      seconds(time, 11);
      expect(rig.phone.numbers, [ravi, meera]);
      expect(rig.alarm.reached, 2);
      expect(rig.reporter.calls.last, 'sms 2/2');
      seconds(time, 200);
      expect(rig.phone.messages, hasLength(2));
    });

    timed('stop being tried after three rounds', (time, rig) {
      rig.phone.failing.addAll([ravi, meera]);
      rig.alarm.sos();
      seconds(time, 300);
      expect(rig.alarm.reached, 0);
      expect(rig.alarm.retrying, isFalse);
      expect(rig.toBand, isNot(contains(BandCommand.helpNotified)));
      expect(rig.log.entries.where((e) => e.text.startsWith('Trying')),
          hasLength(3));
    });

    timed('stop being tried once the wearer says they are OK', (time, rig) {
      rig.phone.failing.add(meera);
      rig.alarm.sos();
      seconds(time, 3);
      rig.alarm.cancelFromPhone();
      rig.phone.failing.clear();
      seconds(time, 200);
      // Ravi: the alert and the all-clear. Meera: nothing at all.
      expect(rig.phone.numbers, [ravi, ravi]);
    });
  });

  group('false alarm after sending', () {
    timed('tells exactly the people who got the alert', (time, rig) {
      rig.alarm.sos();
      seconds(time, 3);
      rig.alarm.cancelFromPhone();
      seconds(time, 3);
      expect(rig.phone.numbers, [ravi, meera, ravi, meera]);
      expect(rig.phone.messages.last.text, contains('FALSE ALARM'));
      expect(rig.reporter.calls.last, 'cancelled');
    });

    timed('covers a message that was already on its way', (time, rig) {
      rig.phone.smsTime = const Duration(seconds: 2);
      rig.alarm.sos();
      seconds(time, 1);
      rig.alarm.cancelFromPhone();
      seconds(time, 10);
      expect(rig.phone.numbers, [ravi, ravi]);
      expect(rig.phone.messages.last.text, contains('FALSE ALARM'));
    });

    timed('can be switched off', (time, rig) {
      rig.store.sendFalseAlarmSms = false;
      rig.alarm.sos();
      seconds(time, 3);
      rig.alarm.cancelFromPhone();
      seconds(time, 3);
      expect(rig.phone.messages, hasLength(2));
      expect(rig.reporter.calls.last, 'cancelled');
    });

    timed('closing the screen is not a false alarm', (time, rig) {
      rig.alarm.sos();
      seconds(time, 3);
      rig.alarm.close();
      seconds(time, 60);
      expect(rig.phone.messages, hasLength(2));
      expect(rig.reporter.calls, isNot(contains('cancelled')));
      expect(rig.alarm.active, isFalse);
    });
  });

  group('demo', () {
    timed('shows the whole flow and contacts nobody', (time, rig) {
      rig.alarm.startDemo();
      expect(rig.alarm.isDemo, isTrue);
      seconds(time, 13);
      expect(rig.alarm.phase, AlarmPhase.sent);
      rig.alarm.cancelFromPhone();
      seconds(time, 60);
      expect(rig.phone.messages, isEmpty);
      expect(rig.phone.calls, isEmpty);
      expect(rig.reporter.calls, isEmpty);
    });

    timed('gives way to a real fall', (time, rig) {
      rig.alarm.startDemo();
      seconds(time, 4);
      rig.band(BandEventType.fallDetected);
      expect(rig.alarm.isDemo, isFalse);
      expect(rig.alarm.secondsLeft, 10);
      seconds(time, 13);
      expect(rig.phone.numbers, [ravi, meera]);
    });

    timed('gives way to a real SOS, also while it is "sending"', (time, rig) {
      rig.alarm.startDemo();
      seconds(time, 10.5);
      expect(rig.alarm.phase, AlarmPhase.sending);
      rig.band(BandEventType.sos);
      seconds(time, 3);
      expect(rig.phone.numbers, [ravi, meera]);
    });
  });

  timed('calls the first contact only if asked to', (time, rig) {
    rig.alarm.sos();
    seconds(time, 3);
    expect(rig.phone.calls, isEmpty);
    rig.alarm.close();
    rig.store.callFirstContact = true;
    rig.alarm.sos();
    seconds(time, 3);
    expect(rig.phone.calls, [ravi]);
  });

  group('messages', () {
    test('fit in plain SMS characters, whatever the name is', () {
      final text = AlertMessages.alert(AlarmKind.fall, 'Zoë 🌸 आशा');
      expect(text, matches(RegExp(r'^[\x0A\x20-\x7E]+$')));
      expect(text, contains('Zo'));
    });

    test('never promise that help is coming', () {
      for (final text in [
        AlertMessages.alert(AlarmKind.fall, 'Asha'),
        AlertMessages.alert(AlarmKind.sos, ''),
        AlertMessages.falseAlarm('Asha'),
        AlertMessages.test('Asha'),
      ]) {
        expect(text.toLowerCase(), isNot(contains('on the way')));
        expect(text.toLowerCase(), isNot(contains('ambulance')));
      }
      expect(AlertMessages.alert(AlarmKind.sos, ''), contains('The StepSecure'));
    });
  });
}
