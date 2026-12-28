import 'band_protocol.dart';

enum BandConnection {
  /// No band has been chosen yet.
  none,
  connecting,
  connected,

  /// A band is saved but can't be reached. The link keeps trying.
  disconnected,
  bluetoothOff,
  permissionNeeded,
}

class FoundBand {
  const FoundBand({required this.id, required this.name, this.rssi});
  final String id;
  final String name;
  final int? rssi;
}

/// A connection to one band. There are two implementations: Bluetooth, and a
/// simulated band for demos and tests.
abstract class BandLink {
  Stream<BandConnection> get connectionChanges;
  Stream<BandEvent> get events;
  Stream<BandStatus> get statusUpdates;

  /// True for the simulated band, so the UI can always say so.
  bool get isSimulated;

  Stream<List<FoundBand>> scan();
  Future<void> stopScan();

  /// Connects and stays connected: reconnects by itself until [release].
  Future<void> hold(String bandId);

  /// Disconnects and stops reconnecting.
  Future<void> release();

  /// Returns false if the band couldn't be told.
  Future<bool> send(BandCommand command);

  Future<void> dispose();
}
