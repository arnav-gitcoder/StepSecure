import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity_log.dart';
import 'alarm_controller.dart';
import 'alert_messages.dart';
import 'band/band_link.dart';
import 'band/band_protocol.dart';
import 'phone_services.dart';
import 'wearer_store.dart';

/// The one line that tells the wearer whether they are being looked after.
enum Protection {
  ok,
  noBand,
  connecting,
  bandLost,
  bluetoothOff,
  permissionNeeded,
  sensorFault,
  nobodyToAlert,
}

/// Everything that runs while this phone belongs to a wearer: the band, the
/// alarm rules, the log and the background service. One per app, and it keeps
/// running when the screen is closed.
class WearerSession extends ChangeNotifier {
  WearerSession({
    required SharedPreferences prefs,
    required this.phone,
    required AlertReporter reporter,
    required BandLink Function({required bool simulated}) createLink,
    Duration? statusTimeout,
  })  : _prefs = prefs,
        _createLink = createLink,
        _statusTimeout = statusTimeout ?? const Duration(seconds: 15),
        store = WearerStore(prefs),
        log = ActivityLog(prefs) {
    alarm = AlarmController(
      phone: phone,
      store: store,
      log: log,
      reporter: reporter,
      sendToBand: (command) async => await _link?.send(command) ?? false,
    );
    _reporter = reporter;
    store.addListener(_changed);
    alarm.addListener(notifyListeners);
  }

  static const String simulatedBandId = 'simulated-band';
  static const String _sequenceKey = 'wearer_last_event';

  final SharedPreferences _prefs;
  final PhoneServices phone;
  final BandLink Function({required bool simulated}) _createLink;

  /// A connected band that goes quiet for this long is treated as lost.
  final Duration _statusTimeout;

  final WearerStore store;
  final ActivityLog log;
  late final AlarmController alarm;
  late final AlertReporter _reporter;

  BandLink? _link;
  final List<StreamSubscription<Object?>> _subs = [];
  BandConnection _connection = BandConnection.none;
  BandStatus? _status;
  DateTime? _statusAt;
  Timer? _watchdog;
  PhonePermissions _permissions = const PhonePermissions.all();
  Protection? _announced;
  bool _started = false;

  BandLink? get link => _link;
  BandConnection get connection => _connection;
  PhonePermissions get permissions => _permissions;
  bool get isSimulated => _link?.isSimulated ?? false;

  /// The latest reading, or null when there isn't a current one.
  BandStatus? get status =>
      _connection == BandConnection.connected && !_quiet ? _status : null;

  bool get _quiet {
    final at = _statusAt;
    return at == null || DateTime.now().difference(at) > _statusTimeout;
  }

  Protection get protection {
    if (store.bandId == null) return Protection.noBand;
    if (!_permissions.canAlert) return Protection.permissionNeeded;
    switch (_connection) {
      case BandConnection.bluetoothOff:
        return Protection.bluetoothOff;
      case BandConnection.permissionNeeded:
        return Protection.permissionNeeded;
      case BandConnection.none:
      case BandConnection.connecting:
        return Protection.connecting;
      case BandConnection.disconnected:
        return Protection.bandLost;
      case BandConnection.connected:
        break;
    }
    if (_status == null) return Protection.connecting;
    if (_quiet) return Protection.bandLost;
    if (!_status!.sensorOk || !_status!.monitoring) {
      return Protection.sensorFault;
    }
    if (store.contacts.isEmpty && !_reporter.hasCaregivers) {
      return Protection.nobodyToAlert;
    }
    return Protection.ok;
  }

  // ---------- Lifecycle ----------

  Future<void> start() async {
    if (_started) return;
    _started = true;
    await refreshPermissions();
    _watchdog = Timer.periodic(const Duration(seconds: 5), (_) => _changed());
    final id = store.bandId;
    if (id != null) await _attach(id);
  }

  Future<void> stop() async {
    _started = false;
    _watchdog?.cancel();
    await _detach();
    await phone.stopBackground();
    _announced = null;
    notifyListeners();
  }

  Future<void> refreshPermissions() async {
    _permissions = await phone.permissions();
    _changed();
  }

  Future<void> askPermissions() async {
    _permissions = await phone.requestPermissions();
    if (_permissions.bluetooth &&
        _connection == BandConnection.permissionNeeded) {
      final id = store.bandId;
      if (id != null) await _link?.hold(id);
    }
    // The background service can't start before Bluetooth is allowed.
    if (_link != null) {
      await phone.startBackground(describe(protection, store.bandName));
    }
    _changed();
  }

  // ---------- Band ----------

  /// A link for scanning before any band is saved.
  BandLink linkFor({required bool simulated}) {
    final current = _link;
    if (current != null && current.isSimulated == simulated) return current;
    return _createLink(simulated: simulated);
  }

  Future<void> useBand(FoundBand band, BandLink link) async {
    if (!identical(link, _link)) await _detach();
    store.saveBand(band.id, band.name);
    _prefs.remove(_sequenceKey);
    log.add('Band saved: ${band.name}');
    await _attach(band.id, link: link);
  }

  Future<void> forgetBand() async {
    final name = store.bandName;
    final closed = _detach();
    store.forgetBand();
    await closed;
    log.add('Band forgotten: $name');
    await phone.stopBackground();
    _announced = null;
  }

  Future<bool> findBand() async {
    final ok = await _link?.send(BandCommand.find) ?? false;
    log.add(ok ? 'Find band: the band is beeping' : "Couldn't reach the band");
    return ok;
  }

  Future<void> _attach(String id, {BandLink? link}) async {
    if (_link == null) {
      _link = link ?? _createLink(simulated: id == simulatedBandId);
      _subs
        ..add(_link!.connectionChanges.listen(_onConnection))
        ..add(_link!.events.listen(_onEvent))
        ..add(_link!.statusUpdates.listen(_onStatus));
    }
    await phone.startBackground('Connecting to ${store.bandName}');
    await _link!.hold(id);
  }

  /// Forgets the link at once, then closes it. Nothing that arrives while it
  /// is closing can count any more.
  Future<void> _detach() async {
    final link = _link;
    final subs = List.of(_subs);
    _subs.clear();
    _link = null;
    _connection = BandConnection.none;
    _status = null;
    _statusAt = null;
    for (final sub in subs) {
      unawaited(sub.cancel());
    }
    await link?.dispose();
  }

  void _onConnection(BandConnection next) {
    final before = _connection;
    _connection = next;
    if (next == BandConnection.connected) {
      _status = null;
      _statusAt = DateTime.now();
      log.add('Connected to ${store.bandName}');
    } else if (before == BandConnection.connected &&
        next == BandConnection.disconnected) {
      log.add('Lost the connection to ${store.bandName}', important: true);
    }
    _changed();
  }

  void _onStatus(BandStatus status) {
    final before = _status;
    _status = status;
    _statusAt = DateTime.now();
    if ((before?.sensorOk ?? true) && !status.sensorOk) {
      log.add('Band: motion sensor fault. Falls are not being detected',
          important: true);
    } else if (before != null && !before.sensorOk && status.sensorOk) {
      log.add('Band: motion sensor working again');
    }
    _changed();
  }

  void _onEvent(BandEvent event) {
    if (event.type == BandEventType.none) {
      _prefs.remove(_sequenceKey);
      return;
    }
    // The band repeats its last event after a reconnect. Act on it once.
    if (_prefs.getInt(_sequenceKey) == event.sequence) return;
    _prefs.setInt(_sequenceKey, event.sequence);
    alarm.onBandEvent(event);
  }

  // ---------- Status ----------

  void _changed() {
    final now = protection;
    if (_started && _link != null && now != _announced) {
      _announced = now;
      phone.updateBackground(
        describe(now, store.bandName),
        warning: now != Protection.ok && now != Protection.connecting,
      );
    }
    notifyListeners();
  }

  /// Call when something outside this class changed, such as the caregivers.
  void refresh() => _changed();

  static String describe(Protection p, String band) => switch (p) {
        Protection.ok => 'Monitoring for falls',
        Protection.noBand => 'No band connected. Falls are not being detected.',
        Protection.connecting => 'Connecting to $band',
        Protection.bandLost =>
          "Can't reach $band. Falls are not being detected.",
        Protection.bluetoothOff =>
          'Bluetooth is off. Falls are not being detected.',
        Protection.permissionNeeded =>
          'StepSecure is missing a permission it needs to alert people.',
        Protection.sensorFault =>
          'The band has a sensor fault. Falls are not being detected.',
        Protection.nobodyToAlert =>
          'Add an emergency contact so there is someone to alert.',
      };

  // ---------- Test message ----------

  /// Sends the test SMS. Returns how many of the contacts it reached.
  Future<({int reached, int total})> sendTestSms() async {
    final location = await phone.locate();
    final text = AlertMessages.test(store.wearerName, location: location);
    final people = store.contacts;
    var reached = 0;
    for (final person in people) {
      if (await phone.sendSms(person.phone, text)) reached++;
    }
    log.add('Test SMS sent to $reached of ${people.length} contacts');
    return (reached: reached, total: people.length);
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    store.removeListener(_changed);
    _detach();
    alarm.dispose();
    super.dispose();
  }
}
