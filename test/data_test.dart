import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepsecure_app/cloud/invite_code.dart';
import 'package:stepsecure_app/models/alert_model.dart';
import 'package:stepsecure_app/models/emergency_contact.dart';
import 'package:stepsecure_app/models/wearer_status.dart';
import 'package:stepsecure_app/utils/validators.dart';
import 'package:stepsecure_app/wearer/activity_log.dart';
import 'package:stepsecure_app/wearer/band/band_protocol.dart';
import 'package:stepsecure_app/wearer/wearer_store.dart';

import 'support/fakes.dart';

void main() {
  group('band protocol', () {
    test('reads what a band sends', () {
      final event = BandEvent.parse([1, 1, 200, 7])!;
      expect(event.type, BandEventType.fallDetected);
      expect(event.sequence, 200);
      expect(event.ageSeconds, 7);

      const status = BandStatus(
        sensorOk: true,
        monitoring: true,
        alarmActive: false,
        accelerationG: 1.02,
        uptime: Duration(seconds: 70000),
        batteryPercent: null,
      );
      final back = BandStatus.parse(status.encode())!;
      expect(back.accelerationG, closeTo(1.02, 0.001));
      expect(back.uptime.inSeconds, 70000);
      expect(back.batteryPercent, isNull);
      expect(back.sensorOk, isTrue);
      expect(back.alarmActive, isFalse);
    });

    test('ignores anything it does not understand', () {
      expect(BandEvent.parse([]), isNull);
      expect(BandEvent.parse([1, 1]), isNull);
      expect(BandEvent.parse([9, 1, 1, 1]), isNull);
      expect(BandEvent.parse([1, 99, 1, 1]), isNull);
      expect(BandStatus.parse([1, 2, 3]), isNull);
    });
  });

  group('alerts from the database', () {
    test('an unknown status counts as needing attention', () {
      final a = AlertModel.fromMap({'status': 'whatever', 'type': 7},
          id: 'a', wearerId: 'w');
      expect(a.needsAttention, isTrue);
      expect(a.time, isNull);
      expect(a.smsLabel, contains('no result'));
    });

    test('SMS results are reported as they are', () {
      final a = AlertModel.fromMap({
        'type': 'fall',
        'status': 'pending',
        'time': Timestamp.now(),
        'contactsReached': 0,
        'contactsTotal': 2,
      }, id: 'a', wearerId: 'w');
      expect(a.smsLabel, 'SMS sent to 0 of 2 emergency contacts');
    });
  });

  test('a silent phone is never shown as all OK', () {
    final now = DateTime(2026, 12, 28, 12);
    WearerStatus at(Duration ago, [String band = 'ok']) => WearerStatus(
        id: 'w', name: 'Asha', band: band, lastSeen: now.subtract(ago));
    expect(at(const Duration(minutes: 4)).healthAt(now), BandHealth.monitoring);
    expect(at(const Duration(minutes: 17)).healthAt(now), BandHealth.silent);
    expect(at(const Duration(hours: 9), 'stopped').describe(now),
        'Monitoring is switched off');
    expect(at(Duration.zero, 'bandLost').healthAt(now), BandHealth.problem);
    expect(const WearerStatus(id: 'w', name: 'A').healthAt(now),
        BandHealth.unknown);
  });

  test('codes are easy to read out and to type', () {
    for (var i = 0; i < 200; i++) {
      final code = InviteCode.generate();
      expect(code, matches(RegExp(r'^[A-HJKMNP-Z2-9]{8}$')));
      final typed = ' ${InviteCode.display(code).toLowerCase()} ';
      expect(InviteCode.normalize(typed), code);
    }
    expect(InviteCode.normalize('ABC'), isNull);
    expect(InviteCode.normalize('ABCDEFG0'), isNull);
  });

  test('phone numbers become international', () {
    String? n(String raw) =>
        EmergencyContact.normalizePhone(raw, defaultCountryCode: '+91');
    expect(n('98765 43210'), '+919876543210');
    expect(n('098765-43210'), '+919876543210');
    expect(n('+44 20 7946 0958'), '+442079460958');
    expect(n('0044 20 7946 0958'), '+442079460958');
    expect(n('hello'), isNull);
  });

  test('new passwords need length, a number and a symbol', () {
    expect(Validators.newPassword('abcdefgh'), isNotNull);
    expect(Validators.newPassword('abcdefg1'), isNotNull);
    expect(Validators.newPassword('abc 123!x'), isNotNull);
    expect(Validators.newPassword('abcdef1!'), isNull);
    expect(Validators.email('a@b.co'), isNull);
    expect(Validators.email('a@b'), isNotNull);
  });

  group('saved on the phone', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('contacts keep their order and can be changed', () async {
      final prefs = await SharedPreferences.getInstance();
      final store = WearerStore(prefs);
      for (final (name, phone) in [('A', ravi), ('B', meera)]) {
        store.saveContact(EmergencyContact(
            id: '', name: name, phone: phone, relation: ''));
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      store.moveContact(1, 0);
      store.saveContact(store.contacts.first.copyWith(name: 'Bee'));
      final again = WearerStore(prefs);
      expect([for (final c in again.contacts) c.name], ['Bee', 'A']);
      again.deleteContact(again.contacts.first.id);
      expect(WearerStore(prefs).contacts.single.name, 'A');
      await again.eraseAll();
      expect(WearerStore(prefs).contacts, isEmpty);
    });

    test('damaged data is survivable', () async {
      SharedPreferences.setMockInitialValues(
          {'wearer_contacts': '{oops', 'activity_log': '[1,{"t":"x"}]'});
      final prefs = await SharedPreferences.getInstance();
      expect(WearerStore(prefs).contacts, isEmpty);
      expect(ActivityLog(prefs).entries, isEmpty);
    });

    test('the activity list stays short', () async {
      final log = ActivityLog(await SharedPreferences.getInstance());
      for (var i = 0; i < 250; i++) {
        log.add('$i');
      }
      expect(log.entries, hasLength(ActivityLog.maxEntries));
      expect(log.entries.first.text, '249');
    });
  });
}
