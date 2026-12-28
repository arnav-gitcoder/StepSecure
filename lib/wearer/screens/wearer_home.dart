import 'package:material_ui/material_ui.dart';

import '../../app/services.dart';
import '../../app/ui.dart';
import '../band/band_protocol.dart';
import '../wearer_session.dart';
import 'activity_list.dart';
import 'band_setup_screen.dart';
import 'band_simulator_screen.dart';
import 'contacts_screen.dart';
import 'protection_banner.dart';
import 'sos_button.dart';
import 'wearer_settings_screen.dart';

void openScreen(BuildContext context, Widget screen) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );

class WearerHome extends StatelessWidget {
  const WearerHome({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppServices.of(context).session;
    return Scaffold(
      appBar: AppBar(
        title: const Text('StepSecure'),
        actions: [
          IconButton(
            tooltip: 'Emergency contacts',
            icon: const Icon(Icons.contacts_rounded),
            onPressed: () => openScreen(context, const ContactsScreen()),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_rounded),
            onPressed: () => openScreen(context, const WearerSettingsScreen()),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final main = [
            if (!session.phone.isReal) ...[
              const PreviewNote(),
              const SizedBox(height: 14),
            ],
            ProtectionBanner(session: session),
            const SizedBox(height: 14),
            BandPanel(session: session),
            const SizedBox(height: 28),
            SosButton(onFired: session.alarm.sos),
            const SizedBox(height: 20),
            Center(
              child: OutlinedButton.icon(
                onPressed: session.alarm.startDemo,
                icon: const Icon(Icons.play_circle_outline_rounded),
                label: const Text('Try a demo fall (nothing is sent)'),
              ),
            ),
          ];
          if (box.maxWidth < 840) {
            return PageBody(
              children: [...main, ActivityList(log: session.log, limit: 8)],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: PageBody(children: main)),
              Expanded(
                flex: 5,
                child: PageBody(
                  padding: const EdgeInsets.fromLTRB(4, 0, 24, 32),
                  children: [ActivityList(log: session.log, limit: 14)],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Shown wherever this isn't the Android app, so nobody relies on it.
class PreviewNote extends StatelessWidget {
  const PreviewNote({super.key});

  @override
  Widget build(BuildContext context) => const Panel(
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Text(
          'Preview only: no SMS is really sent from here. Use the Android '
          'app to protect someone.',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      );
}

/// Which band, how it is doing, and what the wearer can do with it.
class BandPanel extends StatelessWidget {
  const BandPanel({super.key, required this.session});
  final WearerSession session;

  static String _uptime(Duration d) => d.inHours > 0
      ? '${d.inHours} h ${d.inMinutes % 60} min'
      : d.inMinutes > 0
          ? '${d.inMinutes} min'
          : '${d.inSeconds} s';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final theme = Theme.of(context);
          if (session.store.bandId == null) {
            return Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No band yet', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  const Text('SOS works without one. Connect a band to '
                      'detect falls.'),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () =>
                        openScreen(context, const BandSetupScreen()),
                    icon: const Icon(Icons.bluetooth_searching_rounded),
                    label: const Text('Connect a band'),
                  ),
                ],
              ),
            );
          }
          final BandStatus? status = session.status;
          return Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(status == null
                        ? Icons.bluetooth_disabled_rounded
                        : Icons.bluetooth_connected_rounded),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        status == null
                            ? session.store.bandName
                            : 'Connected to ${session.store.bandName}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                if (status != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 20,
                    runSpacing: 4,
                    children: [
                      Text('Movement: '
                          '${status.accelerationG.toStringAsFixed(2)} g'),
                      Text('On for: ${_uptime(status.uptime)}'),
                      if (status.batteryPercent != null)
                        Text('Battery: ${status.batteryPercent}%'),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (status != null)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await session.findBand();
                          if (!context.mounted) return;
                          showMessage(
                            context,
                            ok
                                ? 'The band is beeping.'
                                : "Couldn't reach the band.",
                          );
                        },
                        icon: const Icon(Icons.volume_up_rounded),
                        label: const Text('Find band'),
                      ),
                    if (session.isSimulated)
                      OutlinedButton.icon(
                        onPressed: () =>
                            openScreen(context, const BandSimulatorScreen()),
                        icon: const Icon(Icons.tune_rounded),
                        label: const Text('Simulator'),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      );
}
