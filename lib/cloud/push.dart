import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'caregiver_cloud.dart';

enum PushState {
  /// This build has no notification service, or this isn't a phone.
  unavailable,
  off,
  denied,
  on,
}

/// Registers this phone for alerts sent by the notification service.
class PushRegistration extends ChangeNotifier {
  PushRegistration(this._cloud, this._prefs);

  static const String _wantedKey = 'push_wanted';

  final CaregiverCloud _cloud;
  final SharedPreferences _prefs;
  PushState _state = supported ? PushState.off : PushState.unavailable;
  StreamSubscription<String>? _refreshSub;
  String? _token;

  PushState get state => _state;
  static bool get supported => AppConfig.hasService && !kIsWeb;

  void _set(PushState next) {
    _state = next;
    notifyListeners();
  }

  /// The switch in Settings. Remembered, so "off" stays off.
  Future<void> setWanted(bool wanted) async {
    await _prefs.setBool(_wantedKey, wanted);
    await (wanted ? enable() : disable());
  }

  /// Called when the caregiver's screens open. On unless switched off.
  Future<void> startIfWanted() async {
    if (_prefs.getBool(_wantedKey) ?? true) await enable();
  }

  /// Turns notifications on, asking for permission if needed.
  // The token calls are deprecated in favour of installation IDs, which need
  // an extra Firebase setting. Tokens keep working without one.
  Future<void> enable() async {
    if (!supported) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        _set(PushState.denied);
        return;
      }
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token == null) {
        _set(PushState.off);
        return;
      }
      _token = token;
      await _cloud.saveToken(token);
      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = messaging.onTokenRefresh.listen((fresh) async {
        _token = fresh;
        try {
          await _cloud.saveToken(fresh);
        } catch (e) {
          debugPrint('Token refresh: $e');
        }
      });
      _set(PushState.on);
    } catch (e) {
      debugPrint('Push registration failed: $e');
      _set(PushState.off);
    }
  }

  /// Call before signing out, so the next person to use this phone doesn't
  /// get this caregiver's alerts.
  Future<void> disable() async {
    await _refreshSub?.cancel();
    final token = _token;
    _token = null;
    if (token != null) {
      try {
        await _cloud.removeToken(token).timeout(const Duration(seconds: 5));
        // ignore: deprecated_member_use
        await FirebaseMessaging.instance.deleteToken();
      } catch (e) {
        debugPrint('Token removal: $e');
      }
    }
    _set(supported ? PushState.off : PushState.unavailable);
  }

  @override
  void dispose() {
    _refreshSub?.cancel();
    super.dispose();
  }
}
