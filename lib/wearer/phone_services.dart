import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

class PhoneLocation {
  const PhoneLocation({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.takenAt,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime? takenAt;

  String get mapsLink => 'https://maps.google.com/?q='
      '${latitude.toStringAsFixed(5)},${longitude.toStringAsFixed(5)}';
}

/// Everything an alert needs from the phone itself.
abstract class PhoneServices {
  /// True only if the phone's network accepted every part of the message.
  Future<bool> sendSms(String number, String text);
  Future<bool> call(String number);

  /// Best position available within [timeout], or null.
  Future<PhoneLocation?> locate({Duration timeout});

  /// Keeps the app running, and shows [status] in the notification bar.
  Future<void> startBackground(String status);
  Future<void> updateBackground(String status, {bool warning});
  Future<void> stopBackground();

  /// Sound, vibration, and the alarm screen over the lock screen.
  Future<void> startAlarm(String title, String text);
  Future<void> stopAlarm();

  Future<PhonePermissions> permissions();
  Future<PhonePermissions> requestPermissions();
  Future<bool> openSystemSettings();
  Future<void> requestIgnoreBatteryOptimisation();

  /// True when messages are really sent. False in the browser preview.
  bool get isReal;
}

class PhonePermissions {
  const PhonePermissions({
    required this.bluetooth,
    required this.sms,
    required this.location,
    required this.notifications,
    required this.phone,
    required this.unrestrictedBattery,
  });

  const PhonePermissions.all()
      : bluetooth = true,
        sms = true,
        location = true,
        notifications = true,
        phone = true,
        unrestrictedBattery = true;

  final bool bluetooth;
  final bool sms;
  final bool location;
  final bool notifications;
  final bool phone;
  final bool unrestrictedBattery;

  /// Without these two an alert can't be raised or sent.
  bool get canAlert => bluetooth && sms;
}

class AndroidPhoneServices implements PhoneServices {
  static const MethodChannel _channel = MethodChannel('stepsecure/phone');

  @override
  bool get isReal => true;

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      debugPrint('$method failed: ${e.code}');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> sendSms(String number, String text) async =>
      await _invoke<bool>('sendSms', {'number': number, 'text': text}) ?? false;

  @override
  Future<bool> call(String number) async =>
      await _invoke<bool>('call', {'number': number}) ?? false;

  @override
  Future<PhoneLocation?> locate({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeout,
        ),
      );
      return _convert(position);
    } catch (_) {
      // Indoors or GPS off: a recent known position beats none. The message
      // says how old it is.
      try {
        final last = await Geolocator.getLastKnownPosition();
        return last == null ? null : _convert(last);
      } catch (_) {
        return null;
      }
    }
  }

  PhoneLocation _convert(Position p) => PhoneLocation(
        latitude: p.latitude,
        longitude: p.longitude,
        accuracyMeters: p.accuracy,
        takenAt: p.timestamp,
      );

  @override
  Future<void> startBackground(String status) =>
      _invoke<void>('startBackground', {'status': status});

  @override
  Future<void> updateBackground(String status, {bool warning = false}) =>
      _invoke<void>(
          'updateBackground', {'status': status, 'warning': warning});

  @override
  Future<void> stopBackground() => _invoke<void>('stopBackground');

  @override
  Future<void> startAlarm(String title, String text) =>
      _invoke<void>('startAlarm', {'title': title, 'text': text});

  @override
  Future<void> stopAlarm() => _invoke<void>('stopAlarm');

  @override
  Future<PhonePermissions> permissions() async => PhonePermissions(
        bluetooth: await Permission.bluetoothScan.isGranted &&
            await Permission.bluetoothConnect.isGranted,
        sms: await Permission.sms.isGranted,
        location: await Permission.locationWhenInUse.isGranted,
        notifications: await Permission.notification.isGranted,
        phone: await Permission.phone.isGranted,
        unrestrictedBattery:
            await _invoke<bool>('ignoresBatteryOptimisation') ?? false,
      );

  @override
  Future<PhonePermissions> requestPermissions() async {
    await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.sms,
      Permission.locationWhenInUse,
      Permission.notification,
      Permission.phone,
    ].request();
    return permissions();
  }

  @override
  Future<bool> openSystemSettings() => openAppSettings();

  @override
  Future<void> requestIgnoreBatteryOptimisation() =>
      _invoke<void>('requestIgnoreBatteryOptimisation');
}

/// Used where there is no phone, such as the browser preview. It records what
/// would have been sent and never contacts anyone.
class PreviewPhoneServices implements PhoneServices {
  final List<({String number, String text})> messages = [];
  final List<String> calls = [];
  bool alarmOn = false;

  @override
  bool get isReal => false;

  @override
  Future<bool> sendSms(String number, String text) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    messages.add((number: number, text: text));
    debugPrint('PREVIEW SMS to $number: ${text.replaceAll('\n', ' / ')}');
    return true;
  }

  @override
  Future<bool> call(String number) async {
    calls.add(number);
    return true;
  }

  @override
  Future<PhoneLocation?> locate({
    Duration timeout = const Duration(seconds: 8),
  }) async =>
      const PhoneLocation(
          latitude: 28.61390, longitude: 77.20900, accuracyMeters: 12);

  @override
  Future<void> startBackground(String status) async {}
  @override
  Future<void> updateBackground(String status, {bool warning = false}) async {}
  @override
  Future<void> stopBackground() async {}
  @override
  Future<void> startAlarm(String title, String text) async => alarmOn = true;
  @override
  Future<void> stopAlarm() async => alarmOn = false;
  @override
  Future<PhonePermissions> permissions() async => const PhonePermissions.all();
  @override
  Future<PhonePermissions> requestPermissions() => permissions();
  @override
  Future<bool> openSystemSettings() async => false;
  @override
  Future<void> requestIgnoreBatteryOptimisation() async {}
}
