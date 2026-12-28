import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/alert_model.dart';
import '../models/emergency_contact.dart';
import '../models/wearer_status.dart';
import 'invite_code.dart';

class InviteException implements Exception {
  const InviteException(this.message);
  final String message;
}

/// One wearer this caregiver is linked to.
class WatchedWearer {
  WatchedWearer(this.id, this.name);
  final String id;

  /// The name saved when linking. [status] has the current one.
  final String name;
  WearerStatus? status;
  List<AlertModel> alerts = [];
  bool alertsLoaded = false;
  Object? error;

  String get displayName {
    final current = status?.name ?? '';
    return current.isNotEmpty ? current : name;
  }
}

/// The caregiver's side of the cloud: the people they look after, live.
class CaregiverCloud extends ChangeNotifier {
  CaregiverCloud({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
  })  : _auth = auth,
        _db = firestore {
    _authSub = _auth.authStateChanges().listen((_) => _restart());
  }

  static const int liveAlerts = 50;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<Object?>? _watchingSub;
  final Map<String, List<StreamSubscription<Object?>>> _wearerSubs = {};
  final Map<String, WatchedWearer> _wearers = {};
  bool _active = false;
  bool _loaded = false;
  Object? _error;

  bool get loaded => _loaded;
  Object? get error => _error;
  String? get uid => _auth.currentUser?.uid;

  List<WatchedWearer> get wearers => _wearers.values.toList()
    ..sort((a, b) =>
        a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));

  /// Every alert loaded so far, newest first.
  List<AlertModel> get alerts {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    return _wearers.values.expand((w) => w.alerts).toList()
      ..sort((a, b) => (b.time ?? epoch).compareTo(a.time ?? epoch));
  }

  List<AlertModel> get openAlerts =>
      alerts.where((a) => a.needsAttention).toList();

  bool get alertsLoaded =>
      _loaded && _wearers.values.every((w) => w.alertsLoaded);

  WatchedWearer? wearer(String id) => _wearers[id];

  void start() {
    if (_active) return;
    _active = true;
    _restart();
  }

  void stop() {
    _active = false;
    _clear();
    notifyListeners();
  }

  void retry() => _restart();

  void _clear() {
    _watchingSub?.cancel();
    for (final id in _wearerSubs.keys.toList()) {
      _unwatch(id);
    }
    _loaded = false;
    _error = null;
  }

  void _unwatch(String id) {
    for (final sub in _wearerSubs.remove(id) ?? const []) {
      sub.cancel();
    }
    _wearers.remove(id);
  }

  void _restart() {
    _clear();
    notifyListeners();
    final id = uid;
    if (!_active || id == null) return;
    _watchingSub = _db
        .collection('users')
        .doc(id)
        .collection('watching')
        .snapshots(includeMetadataChanges: true)
        .listen((snap) {
      final ids = {for (final d in snap.docs) d.id};
      for (final gone in _wearers.keys.toSet().difference(ids)) {
        _unwatch(gone);
      }
      for (final d in snap.docs) {
        // A link still on its way to the server doesn't grant access yet.
        // Listening now would be refused, and refused for good.
        if (!_wearers.containsKey(d.id) && !d.metadata.hasPendingWrites) {
          _watch(d.id, d.data()['name'] as String? ?? 'Wearer');
        }
      }
      _loaded = true;
      _error = null;
      notifyListeners();
    }, onError: (Object e) {
      _error = e;
      _loaded = true;
      notifyListeners();
    });
  }

  void _watch(String id, String name) {
    final wearer = _wearers[id] = WatchedWearer(id, name);
    final ref = _db.collection('wearers').doc(id);
    void failed(Object e) {
      wearer
        ..error = e
        ..alertsLoaded = true;
      notifyListeners();
    }

    _wearerSubs[id] = [
      ref.snapshots().listen((snap) {
        final data = snap.data();
        wearer.status = data == null ? null : WearerStatus.fromMap(id, data);
        notifyListeners();
      }, onError: failed),
      ref
          .collection('alerts')
          .orderBy('time', descending: true)
          .limit(liveAlerts)
          .snapshots()
          .listen((snap) {
        final live = [
          for (final d in snap.docs)
            AlertModel.fromMap(d.data(), id: d.id, wearerId: id),
        ];
        final liveIds = {for (final a in live) a.id};
        final oldest = live.isEmpty ? null : live.last.time;
        // Keep older pages that were loaded on request.
        wearer
          ..alerts = [
            ...live,
            ...wearer.alerts.where((a) =>
                !liveIds.contains(a.id) &&
                oldest != null &&
                a.time != null &&
                !a.time!.isAfter(oldest)),
          ]
          ..alertsLoaded = true
          ..error = null;
        notifyListeners();
      }, onError: failed),
    ];
  }

  /// False when every wearer's whole history is already loaded.
  bool get canHaveOlder =>
      _wearers.values.any((w) => w.alerts.length >= liveAlerts);

  /// Loads the next older page for every wearer. Returns false when there is
  /// nothing older.
  Future<bool> loadOlder() async {
    var any = false;
    for (final w in _wearers.values.toList()) {
      if (w.alerts.length < liveAlerts || w.alerts.last.time == null) continue;
      final page = await _db
          .collection('wearers')
          .doc(w.id)
          .collection('alerts')
          .orderBy('time', descending: true)
          .startAfter([Timestamp.fromDate(w.alerts.last.time!)])
          .limit(liveAlerts)
          .get();
      final known = {for (final a in w.alerts) a.id};
      final fresh = [
        for (final d in page.docs)
          if (!known.contains(d.id))
            AlertModel.fromMap(d.data(), id: d.id, wearerId: w.id),
      ];
      any = any || fresh.isNotEmpty;
      w.alerts = [...w.alerts, ...fresh];
    }
    notifyListeners();
    return any;
  }

  /// Tells everyone that this caregiver is dealing with the alert.
  ///
  /// A transaction, so it can't undo a newer change, and it fails when
  /// offline instead of pretending. Returns false if someone else got there
  /// first or the wearer cancelled.
  Future<bool> acknowledge(AlertModel alert) async {
    final me = _auth.currentUser;
    if (me == null) return false;
    final ref = _db
        .collection('wearers')
        .doc(alert.wearerId)
        .collection('alerts')
        .doc(alert.id);
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      if (AlertStatus.parse(snap.data()?['status']) != AlertStatus.pending) {
        return false;
      }
      tx.update(ref, {
        'status': 'acknowledged',
        'acknowledgedBy': me.uid,
        'acknowledgedByName': _myName(me),
        'acknowledgedAt': FieldValue.serverTimestamp(),
      });
      return true;
    }, timeout: const Duration(seconds: 12));
  }

  static String _myName(User user) {
    final name = user.displayName?.trim() ?? '';
    return name.isEmpty ? 'A caregiver' : name;
  }

  Stream<List<EmergencyContact>> contacts(String wearerId) => _db
      .collection('wearers')
      .doc(wearerId)
      .collection('contacts')
      .orderBy('priority')
      .snapshots()
      .map((snap) => [
            for (final d in snap.docs)
              EmergencyContact.fromMap(d.data(), docId: d.id),
          ]);

  // ---------- Linking ----------

  /// Uses a one-time code. The code is deleted in the same step that creates
  /// the link, so it can't be used twice.
  Future<String> redeem(String input) async {
    final me = _auth.currentUser;
    if (me == null) throw const InviteException('Please sign in again.');
    final code = InviteCode.normalize(input);
    if (code == null) {
      throw const InviteException(
          'A code has 8 letters and numbers. Check it and try again.');
    }
    const invalid = InviteException(
        "That code isn't valid. It may have expired or been used. "
        'Ask the wearer for a new one.');

    final inviteRef = _db.collection('invites').doc(code);
    final invite = await inviteRef
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 12));
    final data = invite.data();
    final wearerId = data?['wearerId'];
    final expires = data?['expiresAt'];
    if (wearerId is! String ||
        expires is! Timestamp ||
        expires.toDate().isBefore(DateTime.now())) {
      throw invalid;
    }
    if (wearerId == me.uid) {
      throw const InviteException(
          'This code is from your own account. A caregiver needs to use it '
          'on their phone, signed in as themselves.');
    }
    final name = data?['wearerName'] as String? ?? 'Wearer';
    final batch = _db.batch()
      ..set(
        _db
            .collection('wearers')
            .doc(wearerId)
            .collection('caregivers')
            .doc(me.uid),
        {
          'name': _myName(me),
          'code': code,
          'linkedAt': FieldValue.serverTimestamp(),
        },
      )
      ..set(
        _db
            .collection('users')
            .doc(me.uid)
            .collection('watching')
            .doc(wearerId),
        {'name': name, 'linkedAt': FieldValue.serverTimestamp()},
      )
      ..delete(inviteRef);
    try {
      await batch.commit().timeout(const Duration(seconds: 12));
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw invalid;
      rethrow;
    }
    return name;
  }

  Future<void> unlink(String wearerId) async {
    final id = uid;
    if (id == null) return;
    final batch = _db.batch()
      ..delete(_db
          .collection('wearers')
          .doc(wearerId)
          .collection('caregivers')
          .doc(id))
      ..delete(_db
          .collection('users')
          .doc(id)
          .collection('watching')
          .doc(wearerId));
    await batch.commit().timeout(const Duration(seconds: 12));
  }

  // ---------- Push notifications ----------

  static String _tokenId(String token) =>
      base64Url.encode(utf8.encode(token)).replaceAll('=', '').substring(
          0, 40);

  Future<void> saveToken(String token) async {
    final id = uid;
    if (id == null) return;
    await _db
        .collection('users')
        .doc(id)
        .collection('devices')
        .doc(_tokenId(token))
        .set({'token': token, 'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<void> removeToken(String token) async {
    final id = uid;
    if (id == null) return;
    await _db
        .collection('users')
        .doc(id)
        .collection('devices')
        .doc(_tokenId(token))
        .delete();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _clear();
    super.dispose();
  }
}
