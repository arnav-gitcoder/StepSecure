import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:universal_ble/universal_ble.dart';

import 'band_link.dart';
import 'band_protocol.dart';

/// Talks to a real band over Bluetooth Low Energy.
class BleBandLink implements BandLink {
  BleBandLink() {
    _availabilitySub = UniversalBle.availabilityStream.listen(_onAvailability);
  }

  final _connection = StreamController<BandConnection>.broadcast();
  final _events = StreamController<BandEvent>.broadcast();
  final _status = StreamController<BandStatus>.broadcast();

  StreamSubscription<AvailabilityState>? _availabilitySub;
  StreamSubscription<BleDevice>? _scanSub;
  StreamSubscription<bool>? _connectionSub;
  StreamSubscription<Uint8List>? _eventSub;
  StreamSubscription<Uint8List>? _statusSub;

  String? _bandId;
  Timer? _retry;
  int _attempt = 0;
  bool _connecting = false;
  bool _ready = false;
  bool _disposed = false;

  @override
  bool get isSimulated => false;

  @override
  Stream<BandConnection> get connectionChanges => _connection.stream;
  @override
  Stream<BandEvent> get events => _events.stream;
  @override
  Stream<BandStatus> get statusUpdates => _status.stream;

  void _emit(BandConnection state) {
    if (!_disposed) _connection.add(state);
  }

  void _onAvailability(AvailabilityState state) {
    if (_bandId == null) return;
    if (state == AvailabilityState.poweredOn) {
      _attempt = 0;
      _scheduleConnect(Duration.zero);
    } else if (state == AvailabilityState.poweredOff) {
      _ready = false;
      _emit(BandConnection.bluetoothOff);
    }
  }

  // ---------- Scanning ----------

  @override
  Stream<List<FoundBand>> scan() {
    final found = <String, FoundBand>{};
    late final StreamController<List<FoundBand>> out;
    out = StreamController<List<FoundBand>>(
      onListen: () async {
        _scanSub = UniversalBle.scanStream.listen((device) {
          final name = device.name ?? '';
          final isBand = name == BandProtocol.deviceName ||
              device.services.contains(BandProtocol.service);
          if (!isBand || out.isClosed) return;
          found[device.deviceId] = FoundBand(
            id: device.deviceId,
            name: name.isEmpty ? BandProtocol.deviceName : name,
            rssi: device.rssi,
          );
          out.add(found.values.toList()
            ..sort((a, b) => (b.rssi ?? -999).compareTo(a.rssi ?? -999)));
        });
        try {
          await UniversalBle.startScan();
        } catch (e) {
          if (!out.isClosed) out.addError(e);
        }
      },
      onCancel: stopScan,
    );
    return out.stream;
  }

  @override
  Future<void> stopScan() async {
    await _scanSub?.cancel();
    _scanSub = null;
    try {
      await UniversalBle.stopScan();
    } catch (_) {
      // Bluetooth was turned off mid-scan: nothing is left to stop.
    }
  }

  // ---------- Connection ----------

  @override
  Future<void> hold(String bandId) async {
    if (_bandId != null && _bandId != bandId) await release();
    _bandId = bandId;
    _attempt = 0;
    await _connectionSub?.cancel();
    _connectionSub = UniversalBle.connectionStream(bandId).listen((connected) {
      if (connected || _bandId == null) return;
      final wasReady = _ready;
      _ready = false;
      if (wasReady) _attempt = 0;
      _emit(BandConnection.disconnected);
      if (!_connecting) _scheduleConnect(const Duration(seconds: 1));
    });
    await _connect();
  }

  void _scheduleConnect(Duration delay) {
    _retry?.cancel();
    if (_disposed || _bandId == null) return;
    _retry = Timer(delay, _connect);
  }

  Future<void> _connect() async {
    final id = _bandId;
    if (id == null || _connecting || _ready || _disposed) return;
    _connecting = true;
    _emit(BandConnection.connecting);
    try {
      final radio = await UniversalBle.getBluetoothAvailabilityState();
      if (radio == AvailabilityState.poweredOff) {
        _emit(BandConnection.bluetoothOff);
        return; // Resumes from _onAvailability.
      }
      if (radio == AvailabilityState.unauthorized) {
        _emit(BandConnection.permissionNeeded);
        _attempt++;
        _scheduleConnect(_backoff());
        return;
      }

      await UniversalBle.connect(id, timeout: const Duration(seconds: 20));
      if (_bandId != id) return;
      await UniversalBle.discoverServices(id);

      await _eventSub?.cancel();
      await _statusSub?.cancel();
      _eventSub = UniversalBle.characteristicValueStream(
              id, BandProtocol.eventChar)
          .listen(_onEventBytes);
      _statusSub = UniversalBle.characteristicValueStream(
              id, BandProtocol.statusChar)
          .listen((bytes) {
        final status = BandStatus.parse(bytes);
        if (status != null) _status.add(status);
      });
      await UniversalBle.subscribeNotifications(
          id, BandProtocol.service, BandProtocol.eventChar);
      await UniversalBle.subscribeNotifications(
          id, BandProtocol.service, BandProtocol.statusChar);

      _ready = true;
      _attempt = 0;
      _emit(BandConnection.connected);

      // The band keeps its latest event, so a fall that happened while the
      // phone was out of range is still picked up here.
      _onEventBytes(await UniversalBle.read(
          id, BandProtocol.service, BandProtocol.eventChar));
    } catch (e) {
      debugPrint('Band connection failed: $e');
      if (_ready || _bandId != id) return;
      _emit(BandConnection.disconnected);
      _attempt++;
      _scheduleConnect(_backoff());
    } finally {
      _connecting = false;
    }
  }

  /// 2, 4, 8, 16, then every 30 seconds. Never gives up: a silent band is a
  /// person nobody is watching over.
  Duration _backoff() =>
      Duration(seconds: _attempt >= 5 ? 30 : 1 << _attempt);

  void _onEventBytes(List<int> bytes) {
    final event = BandEvent.parse(bytes);
    if (event != null && !_disposed) _events.add(event);
  }

  @override
  Future<void> release() async {
    final id = _bandId;
    _bandId = null;
    _ready = false;
    _retry?.cancel();
    await _connectionSub?.cancel();
    await _eventSub?.cancel();
    await _statusSub?.cancel();
    if (id != null) {
      try {
        await UniversalBle.disconnect(id, timeout: const Duration(seconds: 5));
      } catch (_) {
        // Already gone.
      }
    }
    _emit(BandConnection.none);
  }

  @override
  Future<bool> send(BandCommand command) async {
    final id = _bandId;
    if (id == null || !_ready) return false;
    try {
      await UniversalBle.write(
        id,
        BandProtocol.service,
        BandProtocol.commandChar,
        command.encode(),
        timeout: const Duration(seconds: 5),
      );
      return true;
    } catch (e) {
      debugPrint('Band command failed: $e');
      return false;
    }
  }

  @override
  Future<void> dispose() async {
    await release();
    _disposed = true;
    await _availabilitySub?.cancel();
    await _connection.close();
    await _events.close();
    await _status.close();
  }
}
