import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ActivityEntry {
  const ActivityEntry(this.time, this.text, {this.important = false});

  final DateTime time;
  final String text;
  final bool important;

  Map<String, dynamic> toJson() => {
        't': time.millisecondsSinceEpoch,
        'x': text,
        if (important) 'i': 1,
      };

  static ActivityEntry? fromJson(Object? raw) {
    if (raw is! Map || raw['t'] is! int || raw['x'] is! String) return null;
    return ActivityEntry(
      DateTime.fromMillisecondsSinceEpoch(raw['t'] as int),
      raw['x'] as String,
      important: raw['i'] == 1,
    );
  }
}

/// What happened on this phone, newest first. Kept on the phone only.
class ActivityLog extends ChangeNotifier {
  ActivityLog(this._prefs, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now {
    try {
      final raw = jsonDecode(_prefs.getString(_key) ?? '[]');
      if (raw is List) {
        _entries.addAll(raw.map(ActivityEntry.fromJson).nonNulls);
      }
    } on FormatException {
      // A damaged log is not worth failing over. Start a new one.
    }
  }

  static const String _key = 'activity_log';
  static const int maxEntries = 200;

  final SharedPreferences _prefs;
  final DateTime Function() _clock;
  final List<ActivityEntry> _entries = [];

  List<ActivityEntry> get entries => List.unmodifiable(_entries);

  void add(String text, {bool important = false}) {
    _entries.insert(0, ActivityEntry(_clock(), text, important: important));
    if (_entries.length > maxEntries) {
      _entries.removeRange(maxEntries, _entries.length);
    }
    _save();
    notifyListeners();
  }

  void clear() {
    _entries.clear();
    _save();
    notifyListeners();
  }

  void _save() {
    _prefs.setString(
      _key,
      jsonEncode(_entries.map((e) => e.toJson()).toList()),
    );
  }
}
