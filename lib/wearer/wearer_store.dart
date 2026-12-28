import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/emergency_contact.dart';

/// The wearer's settings and emergency contacts, saved on this phone.
///
/// They live here, not in the cloud, because an alert has to work with no
/// internet and no account.
class WearerStore extends ChangeNotifier {
  WearerStore(this._prefs) {
    try {
      final raw = jsonDecode(_prefs.getString(_contactsKey) ?? '[]');
      if (raw is List) {
        for (final item in raw.whereType<Map>()) {
          _contacts
              .add(EmergencyContact.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    } on FormatException {
      // Unreadable data: start with an empty list. The home screen then warns
      // that there is nobody to alert.
    }
  }

  static const String _contactsKey = 'wearer_contacts';
  static const String _nameKey = 'wearer_name';
  static const String _callKey = 'wearer_call_first';
  static const String _falseAlarmKey = 'wearer_false_alarm_sms';
  static const String _bandIdKey = 'wearer_band_id';
  static const String _bandNameKey = 'wearer_band_name';
  static const String _setupKey = 'wearer_setup_done';

  static const int maxContacts = 10;

  final SharedPreferences _prefs;
  final List<EmergencyContact> _contacts = [];

  /// In the order they are alerted.
  List<EmergencyContact> get contacts => List.unmodifiable(_contacts);

  String get wearerName => _prefs.getString(_nameKey) ?? '';
  set wearerName(String value) => _set(_nameKey, value.trim());

  /// After the SMS, start a phone call to the first contact.
  bool get callFirstContact => _prefs.getBool(_callKey) ?? false;
  set callFirstContact(bool value) => _set(_callKey, value);

  /// Tell contacts if an alert that already went out was a false alarm.
  bool get sendFalseAlarmSms => _prefs.getBool(_falseAlarmKey) ?? true;
  set sendFalseAlarmSms(bool value) => _set(_falseAlarmKey, value);

  bool get setupDone => _prefs.getBool(_setupKey) ?? false;
  set setupDone(bool value) => _set(_setupKey, value);

  String? get bandId => _prefs.getString(_bandIdKey);
  String get bandName => _prefs.getString(_bandNameKey) ?? 'band';

  void saveBand(String id, String name) {
    _prefs.setString(_bandNameKey, name);
    _set(_bandIdKey, id);
  }

  void forgetBand() {
    _prefs.remove(_bandNameKey);
    _prefs.remove(_bandIdKey);
    notifyListeners();
  }

  void _set(String key, Object value) {
    if (value is bool) {
      _prefs.setBool(key, value);
    } else {
      _prefs.setString(key, value as String);
    }
    notifyListeners();
  }

  // ---------- Contacts ----------

  void saveContact(EmergencyContact contact) {
    final index = _contacts.indexWhere((c) => c.id == contact.id);
    if (contact.id.isNotEmpty && index >= 0) {
      _contacts[index] = contact;
    } else {
      _contacts.add(contact.copyWith(
        id: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      ));
    }
    _saveContacts();
  }

  void deleteContact(String id) {
    _contacts.removeWhere((c) => c.id == id);
    _saveContacts();
  }

  void moveContact(int from, int to) {
    final contact = _contacts.removeAt(from);
    _contacts.insert(to.clamp(0, _contacts.length), contact);
    _saveContacts();
  }

  void _saveContacts() {
    for (var i = 0; i < _contacts.length; i++) {
      _contacts[i] = _contacts[i].copyWith(priority: i);
    }
    _prefs.setString(
      _contactsKey,
      jsonEncode([
        for (final c in _contacts) {...c.toMap(), 'id': c.id},
      ]),
    );
    notifyListeners();
  }

  /// Removes everything the wearer entered on this phone.
  Future<void> eraseAll() async {
    _contacts.clear();
    for (final key in [
      _contactsKey, _nameKey, _callKey, _falseAlarmKey,
      _bandIdKey, _bandNameKey, _setupKey,
    ]) {
      await _prefs.remove(key);
    }
    notifyListeners();
  }
}
