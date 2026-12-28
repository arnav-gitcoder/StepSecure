import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account/auth_service.dart';
import '../cloud/caregiver_cloud.dart';
import '../cloud/push.dart';
import '../cloud/service_client.dart';
import '../cloud/wearer_cloud.dart';
import '../wearer/alarm_controller.dart';
import '../wearer/alert_messages.dart';
import '../wearer/band/band_link.dart';
import '../wearer/band/ble_band_link.dart';
import '../wearer/band/simulated_band_link.dart';
import '../wearer/phone_services.dart';
import '../wearer/wearer_session.dart';

/// Who this phone is for.
enum PhoneRole { wearer, caregiver }

/// Everything that needs Firebase.
class Cloud {
  Cloud(
    SharedPreferences prefs, {
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) {
    final a = auth ?? FirebaseAuth.instance;
    final db = firestore ?? FirebaseFirestore.instance;
    service = ServiceClient(auth: a);
    wearer = WearerCloud(auth: a, firestore: db, service: service);
    caregiver = CaregiverCloud(auth: a, firestore: db);
    push = PushRegistration(caregiver, prefs);
  }

  late final ServiceClient service;
  late final WearerCloud wearer;
  late final CaregiverCloud caregiver;
  late final PushRegistration push;
  AuthService get auth => AuthService.instance;
}

/// Used when Firebase couldn't start. The wearer's phone still sends SMS.
class NoReporter implements AlertReporter {
  const NoReporter();
  @override
  bool get hasCaregivers => false;
  @override
  void alertRaised(String alertId, AlarmKind kind, DateTime time) {}
  @override
  void smsFinished(String alertId, int reached, int total) {}
  @override
  void alertCancelled(String alertId) {}
}

/// The app's long-lived objects, and the few rules that connect them.
class AppServices {
  AppServices({
    required this.prefs,
    required PhoneServices phone,
    required this.cloud,
    BandLink Function({required bool simulated})? createLink,
  }) {
    session = WearerSession(
      prefs: prefs,
      phone: phone,
      reporter: cloud?.wearer ?? const NoReporter(),
      createLink: createLink ??
          ({required simulated}) =>
              simulated ? SimulatedBandLink() : BleBandLink(),
    );
    role = ValueNotifier(_readRole());
    themeMode = ValueNotifier(switch (prefs.getString(_themeKey)) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    });
    session.addListener(_shareStatus);
    session.store.addListener(_shareContacts);
    cloud?.wearer.addListener(session.refresh);
    _applyRole();
  }

  // 'theme_mode' is the first version's key, so its users keep their choice.
  static const String _themeKey = 'theme_mode';
  static const String _roleKey = 'phone_role';

  final SharedPreferences prefs;

  /// Null if Firebase couldn't start.
  final Cloud? cloud;
  late final WearerSession session;
  late final ValueNotifier<PhoneRole?> role;
  late final ValueNotifier<ThemeMode> themeMode;

  PhoneRole? _readRole() => switch (prefs.getString(_roleKey)) {
        'wearer' => PhoneRole.wearer,
        'caregiver' => PhoneRole.caregiver,
        _ => null,
      };

  void setTheme(ThemeMode mode) {
    themeMode.value = mode;
    prefs.setString(_themeKey, mode.name);
  }

  Future<void> setRole(PhoneRole? next) async {
    if (next == role.value) return;
    if (role.value == PhoneRole.wearer) {
      await cloud?.wearer.stopSharing();
      await session.stop();
    } else if (role.value == PhoneRole.caregiver) {
      await cloud?.push.disable();
      cloud?.caregiver.stop();
    }
    if (next == null) {
      await prefs.remove(_roleKey);
    } else {
      await prefs.setString(_roleKey, next.name);
    }
    role.value = next;
    _applyRole();
  }

  void _applyRole() {
    if (role.value != PhoneRole.wearer) return;
    _shareStatus();
    _shareContacts();
    cloud?.wearer.startSharing();
    unawaited(session.start());
  }

  void _shareStatus() => cloud?.wearer.update(
        name: session.store.wearerName,
        band: session.protection.name,
        battery: session.status?.batteryPercent,
      );

  void _shareContacts() =>
      cloud?.wearer.updateContacts(session.store.contacts);

  Future<void> signOut() async {
    if (role.value == PhoneRole.wearer) {
      await cloud?.wearer.stopSharing();
    } else {
      await cloud?.push.disable();
      cloud?.caregiver.stop();
    }
    await cloud?.auth.signOut();
    // Ready for whoever signs in next.
    if (role.value == PhoneRole.wearer) cloud?.wearer.startSharing();
  }

  static AppServices of(BuildContext context) => context
      .getInheritedWidgetOfExactType<ServicesScope>()!
      .services;
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({
    super.key,
    required this.services,
    required super.child,
  });

  final AppServices services;

  @override
  bool updateShouldNotify(ServicesScope oldWidget) => false;
}
