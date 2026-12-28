import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/services.dart';
import '../../app/ui.dart';
import '../../config/app_config.dart';
import '../band/band_link.dart';
import '../wearer_session.dart';

/// Finds bands nearby and saves the chosen one.
class BandSetupScreen extends StatefulWidget {
  const BandSetupScreen({super.key});

  @override
  State<BandSetupScreen> createState() => _BandSetupScreenState();
}

class _BandSetupScreenState extends State<BandSetupScreen> {
  static const Duration _scanTime = Duration(seconds: 20);

  late final WearerSession _session = AppServices.of(context).session;
  BandLink? _link;
  StreamSubscription<List<FoundBand>>? _scan;
  Timer? _timeout;
  List<FoundBand> _found = [];
  bool _scanning = false;
  bool _connecting = false;
  String? _error;

  @override
  void dispose() {
    _stop();
    // A link that wasn't kept has nobody else to close it.
    if (!identical(_link, _session.link)) _link?.dispose();
    super.dispose();
  }

  void _stop() {
    _timeout?.cancel();
    _scan?.cancel();
    _scan = null;
    _link?.stopScan();
  }

  Future<void> _search() async {
    setState(() {
      _error = null;
      _found = [];
      _scanning = true;
    });
    if (!_session.permissions.bluetooth) await _session.askPermissions();
    if (!mounted) return;
    if (!_session.permissions.bluetooth) {
      setState(() {
        _scanning = false;
        _error = 'StepSecure needs the "Nearby devices" permission to find '
            'the band. You can allow it in the phone settings.';
      });
      return;
    }
    final link = _link ??= _session.linkFor(simulated: false);
    _scan = link.scan().listen(
      (bands) {
        if (mounted) setState(() => _found = bands);
      },
      onError: (Object e) {
        _stop();
        if (!mounted) return;
        setState(() {
          _scanning = false;
          _error = 'The search failed. Check that Bluetooth is on and try '
              'again.';
        });
      },
    );
    _timeout = Timer(_scanTime, () {
      _stop();
      if (mounted) setState(() => _scanning = false);
    });
  }

  Future<void> _use(FoundBand band, BandLink link) async {
    setState(() => _connecting = true);
    _stop();
    _link = link;
    await _session.useBand(band, link);
    if (!mounted) return;
    showMessage(context, '${band.name} saved. Connecting now.');
    Navigator.pop(context);
  }

  Future<void> _useSimulated() async {
    final link = _session.linkFor(simulated: true);
    await _use(
      const FoundBand(
          id: WearerSession.simulatedBandId, name: 'Simulated band'),
      link,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final real = _session.phone.isReal;
    return Scaffold(
      appBar: AppBar(title: const Text('Connect a band')),
      body: PageBody(
        children: [
          if (real) ...[
            const Text('Switch the band on, keep it within a metre of this '
                'phone, and make sure no other phone is connected to it.'),
            const SizedBox(height: 20),
            BusyButton(
              label: _found.isEmpty && !_scanning
                  ? 'Search for bands'
                  : 'Search again',
              icon: Icons.bluetooth_searching_rounded,
              busy: _scanning || _connecting,
              onPressed: _search,
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              if (!_session.permissions.bluetooth)
                TextButton(
                  onPressed: _session.phone.openSystemSettings,
                  child: const Text('Open phone settings'),
                ),
            ],
            const SizedBox(height: 20),
            for (final band in _found)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.watch_rounded),
                    title: Text(band.name),
                    subtitle: Text(band.id),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _connecting ? null : () => _use(band, _link!),
                  ),
                ),
              ),
            if (_scanning && _found.isEmpty)
              const Text('Looking for StepSecure bands nearby'),
            if (!_scanning && _timeout != null && _found.isEmpty &&
                _error == null)
              const Text('No band found. Check that it is charged and '
                  'switched on, then search again.'),
          ] else
            const Notice(
              icon: Icons.phone_android_rounded,
              title: 'Real bands need the Android app',
              text: 'This is the browser preview. It can only use the '
                  'simulated band, and it never sends an SMS.',
            ),
          if (AppConfig.allowSimulatedBand) ...[
            const SectionTitle('No band at hand?'),
            const Text('The simulated band behaves like the real one, so you '
                'can try every alarm.'),
            if (real) ...[
              const SizedBox(height: 6),
              const Text(
                'SMS messages are real, even with the simulated band.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 14),
            BusyButton(
              label: 'Use the simulated band',
              outlined: true,
              busy: _connecting,
              onPressed: _useSimulated,
            ),
          ],
        ],
      ),
    );
  }
}
