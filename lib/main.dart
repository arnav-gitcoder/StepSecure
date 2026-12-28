import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/services.dart';
import 'config/app_config.dart';
import 'firebase_options.dart';
import 'wearer/phone_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _addFontLicence();

  final prefs = await SharedPreferences.getInstance();
  final cloud = await _startCloud(prefs);
  final onAndroid =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  runApp(StepSecureApp(
    services: AppServices(
      prefs: prefs,
      phone: onAndroid ? AndroidPhoneServices() : PreviewPhoneServices(),
      cloud: cloud,
    ),
  ));
}

/// Null if Firebase can't start. The app still opens, because SOS, fall
/// alerts and SMS don't need it.
Future<Cloud?> _startCloud(SharedPreferences prefs) async {
  try {
    if (Firebase.apps.isEmpty) {
      final real = DefaultFirebaseOptions.currentPlatform;
      await Firebase.initializeApp(
        // A "demo-" project exists only in the emulators, so a test build
        // can't touch real data by mistake.
        options: AppConfig.useEmulators
            ? real.copyWith(projectId: 'demo-stepsecure')
            : real,
      );
    }
    if (AppConfig.useEmulators) {
      await FirebaseAuth.instance
          .useAuthEmulator(AppConfig.emulatorHost, 9099);
      FirebaseFirestore.instance
          .useFirestoreEmulator(AppConfig.emulatorHost, 8080);
    }
    return Cloud(prefs);
  } catch (e) {
    debugPrint('Firebase did not start: $e');
    return null;
  }
}

void _addFontLicence() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['Atkinson Hyperlegible Next'],
      'Copyright 2020-2024 The Atkinson Hyperlegible Next Project Authors.\n\n'
      'Licensed under the SIL Open Font License, Version 1.1. '
      'The full text is at https://openfontlicense.org',
    );
  });
}
