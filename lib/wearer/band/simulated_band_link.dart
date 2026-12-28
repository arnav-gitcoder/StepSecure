import 'dart:async';
import 'dart:math' as math;

import 'band_link.dart';
import 'band_protocol.dart';

/// A band that exists only in software. It follows the same protocol and the
/// same timing as the real one, so the whole app can be demonstrated and
/// tested without hardware.
class SimulatedBandLink implements BandLink {
  SimulatedBandLink({
    this.cancelWindow =
        const Duration(seconds: BandProtocol.cancelWindowSeconds),
  });

  static const String bandId = 'simulated-band';

  final Duration cancelWindow;

  final _connection = StreamController<BandConnection>.broadcast();
  final _events = StreamController<BandEvent>.broadcast();
  final _status = StreamController<BandStatus>.broadcast();
  final _random = math.Random(7);

  final List<BandCommand> received = [];
  final Stopwatch _uptime = Stopwatch();

  Timer? _ticker;
  Timer? _confirm;
  int _sequence = 0;
  bool _connected = false;
  bool _alarm = false;
  bool sensorOk = true;

  bool get connected => _connected;

  @override
  bool get isSimulated => true;
  @override
  Stream<BandConnection> get connectionChanges => _connection.stream;
  @override
  Stream<BandEvent> get events => _events.stream;
  @override
  Stream<BandStatus> get statusUpdates => _status.stream;

  @override
  Stream<List<FoundBand>> scan() => Stream.value(const [
        FoundBand(id: bandId, name: 'Simulated band', rssi: -40),
      ]);

  @override
  Future<void> stopScan() async {}

  @override
  Future<void> hold(String bandId) async {
    _connected = true;
    _uptime.start();
    _connection.add(BandConnection.connected);
    // Like a band that has just been switched on: nothing has happened yet.
    _events.add(const BandEvent(type: BandEventType.none, sequence: 0));
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _tick();
  }

  void _tick() {
    if (!_connected) return;
    _status.add(BandStatus(
      sensorOk: sensorOk,
      monitoring: sensorOk,
      alarmActive: _alarm,
      accelerationG: sensorOk ? 0.99 + _random.nextDouble() * 0.04 : 0,
      uptime: _uptime.elapsed,
      batteryPercent: 82,
    ));
  }

  @override
  Future<void> release() async {
    _ticker?.cancel();
    _confirm?.cancel();
    _connected = false;
    _alarm = false;
    _connection.add(BandConnection.none);
  }

  void _emit(BandEventType type) {
    _sequence = (_sequence + 1) & 0xff;
    if (_connected) _events.add(BandEvent(type: type, sequence: _sequence));
  }

  // ---------- What a person would do to the band ----------

  void fall() {
    if (_alarm) return;
    _alarm = true;
    _emit(BandEventType.fallDetected);
    _confirm = Timer(cancelWindow, () => _emit(BandEventType.fallConfirmed));
  }

  void holdButton() {
    _confirm?.cancel();
    _alarm = true;
    _emit(BandEventType.sos);
  }

  void pressButton() {
    if (!_alarm) return;
    _confirm?.cancel();
    _alarm = false;
    _emit(BandEventType.cancelled);
  }

  void goOutOfRange() {
    _connected = false;
    _connection.add(BandConnection.disconnected);
  }

  void comeBack() {
    _connected = true;
    _connection.add(BandConnection.connected);
    _tick();
  }

  @override
  Future<bool> send(BandCommand command) async {
    if (!_connected) return false;
    received.add(command);
    if (command == BandCommand.stopAlarm) {
      _confirm?.cancel();
      _alarm = false;
    }
    return true;
  }

  @override
  Future<void> dispose() async {
    _ticker?.cancel();
    _confirm?.cancel();
    await _connection.close();
    await _events.close();
    await _status.close();
  }
}
