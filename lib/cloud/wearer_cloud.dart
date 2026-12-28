import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/emergency_contact.dart';
import '../models/wearer_status.dart';
import '../wearer/alarm_controller.dart';
import '../wearer/alert_messages.dart';
import 'invite_code.dart';
import 'service_client.dart';

class LinkedCaregiver {
  const LinkedCaregiver({required this.uid, required this.name});
  final String uid;
  final String name;
}

/// The wearer's side of the cloud. Optional: with nobody signed in, every
/// method does nothing and the phone still alerts people by SMS.
///
/// What leaves the phone: the wearer's name, the band's state and battery,
/// the type and time of an alert, how many SMS got through, and the contact
/// list. Location and motion data never do.
class WearerCloud extends ChangeNotifier implements AlertReporter {
  WearerCloud({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required this.service,
  })  : _auth = auth,
        _db = firestore {
    _authSub = _auth.authStateChanges().listen(_onUser);
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final ServiceClient service;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<Object?>? _caregiverSub;
  StreamSubscription<Object?>? _alertSub;
  Timer? _heartbeat;

  List<LinkedCaregiver> _caregivers = [];
  String? _acknowledgedBy;
  bool _sharing = false;
  String _name = '';
  String _band = 'connecting';
  int? _battery;
  List<EmergencyContact> _contacts = const [];

  List<LinkedCaregiver> get caregivers => List.unmodifiable(_caregivers);

  /// Name of the caregiver who acknowledged the current alert, if any.
  String? get acknowledgedBy => _acknowledgedBy;

  @override
  bool get hasCaregivers => _caregivers.isNotEmpty;

  String? get uid {
    final user = _auth.currentUser;
    return user != null && user.emailVerified ? user.uid : null;
  }

  bool get signedIn => uid != null;

  DocumentReference<Map<String, dynamic>> _me(String uid) =>
      _db.collection('wearers').doc(uid);

  /// Runs a write in the background. Firestore keeps it while offline and
  /// sends it later, so nothing here waits for the network.
  void _quietly(Future<void> Function() write) {
    unawaited(() async {
      try {
        await write();
      } catch (e) {
        debugPrint('Cloud write failed: $e');
      }
    }());
  }

  // ---------- Presence ----------

  /// Called when this phone starts being the wearer's phone.
  void startSharing() {
    _sharing = true;
    _onUser(_auth.currentUser);
  }

  /// Called when the phone switches role or signs out.
  Future<void> stopSharing() async {
    final id = uid;
    if (_sharing && id != null && hasCaregivers) {
      // Tell caregivers that the silence from now on is on purpose. Waits a
      // little, because after signing out the write could no longer be sent.
      try {
        await _me(id).update({
          'band': 'stopped',
          'lastSeen': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('Stop notice: $e');
      }
    }
    _sharing = false;
    _detach();
    notifyListeners();
  }

  void _detach() {
    _heartbeat?.cancel();
    _caregiverSub?.cancel();
    _alertSub?.cancel();
    _caregivers = [];
    _acknowledgedBy = null;
  }

  void _onUser(User? user) {
    _detach();
    final id = uid;
    if (!_sharing || id == null) {
      notifyListeners();
      return;
    }
    _caregiverSub = _me(id).collection('caregivers').snapshots().listen(
      (snap) {
        final before = _caregivers.length;
        _caregivers = [
          for (final d in snap.docs)
            LinkedCaregiver(
              uid: d.id,
              name: d.data()['name'] as String? ?? 'Caregiver',
            ),
        ];
        // The first caregiver has just linked: give them something to see.
        if (before == 0 && _caregivers.isNotEmpty) {
          _publish();
          _publishContacts();
        }
        notifyListeners();
      },
      onError: (Object e) => debugPrint('Caregiver list: $e'),
    );
    _heartbeat =
        Timer.periodic(WearerStatus.reportEvery, (_) => _publish());
    _publish();
    notifyListeners();
  }

  /// Call after signing in on an open screen, so sharing starts at once.
  void refreshUser() => _onUser(_auth.currentUser);

  void update({required String name, required String band, int? battery}) {
    final changed = name != _name || band != _band;
    _name = name;
    _band = band;
    _battery = battery;
    if (changed) _publish();
  }

  void updateContacts(List<EmergencyContact> contacts) {
    if (listEquals(contacts, _contacts)) return;
    _contacts = List.of(contacts);
    _publishContacts();
  }

  void _publish() {
    final id = uid;
    if (!_sharing || id == null || !hasCaregivers) return;
    _quietly(() => _me(id).set({
          'name': _displayName,
          'band': _band,
          if (_battery != null) 'battery': _battery,
          'lastSeen': FieldValue.serverTimestamp(),
        }));
  }

  String get _displayName {
    final name = _name.trim();
    if (name.isNotEmpty) return name;
    final account = _auth.currentUser?.displayName?.trim() ?? '';
    return account.isNotEmpty ? account : 'StepSecure wearer';
  }

  /// Makes the shared list match this phone's list.
  void _publishContacts() {
    final id = uid;
    if (!_sharing || id == null || !hasCaregivers) return;
    final wanted = {for (final c in _contacts) c.id: c};
    _quietly(() async {
      final col = _me(id).collection('contacts');
      final batch = _db.batch();
      for (final c in wanted.values) {
        batch.set(col.doc(c.id), {
          'name': c.name,
          'phone': c.phone,
          'relation': c.relation,
          'priority': c.priority,
        });
      }
      final existing = await col.get();
      for (final d in existing.docs) {
        if (!wanted.containsKey(d.id)) batch.delete(d.reference);
      }
      await batch.commit();
    });
  }

  // ---------- Alerts ----------

  DocumentReference<Map<String, dynamic>> _alert(String uid, String id) =>
      _me(uid).collection('alerts').doc(id);

  @override
  void alertRaised(String alertId, AlarmKind kind, DateTime time) {
    final id = uid;
    _acknowledgedBy = null;
    if (!_sharing || id == null || !hasCaregivers) return;
    _quietly(() async {
      await _alert(id, alertId).set({
        'type': kind.code,
        'status': 'pending',
        'time': Timestamp.fromDate(time),
        'receivedAt': FieldValue.serverTimestamp(),
      });
      // Reached only once the server has the alert, however long that takes.
      await service.notify(alertId);
    });
    _alertSub?.cancel();
    _alertSub = _alert(id, alertId).snapshots().listen(
      (snap) {
        final by = snap.data()?['acknowledgedByName'];
        if (by is String && by != _acknowledgedBy) {
          _acknowledgedBy = by;
          notifyListeners();
        }
      },
      onError: (Object e) => debugPrint('Alert watch: $e'),
    );
  }

  @override
  void smsFinished(String alertId, int reached, int total) {
    final id = uid;
    if (!_sharing || id == null || !hasCaregivers) return;
    _quietly(() => _alert(id, alertId).update({
          'contactsReached': reached,
          'contactsTotal': total,
        }));
  }

  @override
  void alertCancelled(String alertId) {
    final id = uid;
    _alertSub?.cancel();
    if (!_sharing || id == null || !hasCaregivers) return;
    _quietly(() async {
      await _alert(id, alertId).update({
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
      });
      await service.notify(alertId);
    });
  }

  // ---------- Linking ----------

  /// Creates a one-time code. Needs a connection, so it throws when offline.
  Future<({String code, DateTime expires})> createInvite() async {
    final id = uid;
    if (id == null) throw StateError('Not signed in');
    final code = InviteCode.generate();
    final expires = DateTime.now().add(InviteCode.lifetime);
    await _db.collection('invites').doc(code).set({
      'wearerId': id,
      'wearerName': _displayName,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(expires),
    }).timeout(const Duration(seconds: 12));
    return (code: code, expires: expires);
  }

  Future<void> cancelInvite(String code) async {
    try {
      await _db.collection('invites').doc(code).delete();
    } on FirebaseException catch (e) {
      // Already used: the caregiver's app deleted it.
      debugPrint('Invite cleanup: ${e.code}');
    }
  }

  Future<void> removeCaregiver(String caregiverUid) async {
    final id = uid;
    if (id == null) return;
    final batch = _db.batch()
      ..delete(_me(id).collection('caregivers').doc(caregiverUid))
      ..delete(_db
          .collection('users')
          .doc(caregiverUid)
          .collection('watching')
          .doc(id));
    await batch.commit().timeout(const Duration(seconds: 12));
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _detach();
    super.dispose();
  }
}
