import 'package:flutter/foundation.dart';

/// Values chosen when the app is built, with `--dart-define=NAME=value`.
/// See docs/setup.md.
class AppConfig {
  AppConfig._();

  static const String version = '2.0.0';

  /// Address of the notification service, without a trailing slash. Empty
  /// means push notifications and account deletion are switched off, and the
  /// app says so.
  static const String serviceUrl = String.fromEnvironment('SERVICE_URL');
  static bool get hasService => serviceUrl.isNotEmpty;

  /// Use the local Firebase emulators instead of the real project.
  static const bool useEmulators = bool.fromEnvironment('USE_EMULATORS');
  static const String emulatorHost =
      String.fromEnvironment('EMULATOR_HOST', defaultValue: 'localhost');

  /// Offer the simulated band. Always on in debug builds and the browser.
  static const bool _simulatedBand = bool.fromEnvironment('SIMULATED_BAND');
  static bool get allowSimulatedBand =>
      _simulatedBand || kDebugMode || kIsWeb;

  /// Country code added to numbers typed without one.
  static const String defaultCountryCode =
      String.fromEnvironment('COUNTRY_CODE', defaultValue: '+91');
}
