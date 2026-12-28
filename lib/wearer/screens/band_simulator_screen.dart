import 'package:material_ui/material_ui.dart';

import '../../app/services.dart';
import '../../app/ui.dart';
import '../band/simulated_band_link.dart';

/// Does to the simulated band what a person would do to a real one.
class BandSimulatorScreen extends StatelessWidget {
  const BandSimulatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppServices.of(context).session;
    return Scaffold(
      appBar: AppBar(title: const Text('Band simulator')),
      body: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final link = session.link;
          if (link is! SimulatedBandLink) {
            return const PageBody(children: [
              Notice(
                icon: Icons.tune_rounded,
                title: 'No simulated band',
                text: 'The simulated band is not in use any more.',
              ),
            ]);
          }
          Widget action(
                  IconData icon, String title, String text, VoidCallback go) =>
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(icon),
                    title: Text(title),
                    subtitle: Text(text),
                    onTap: go,
                  ),
                ),
              );
          return PageBody(
            children: [
              if (session.phone.isReal) ...[
                Text(
                  'A fall or SOS here sends a real SMS to your contacts.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (link.connected) ...[
                action(Icons.personal_injury_rounded, 'Fall',
                    'The band detects a fall and starts its countdown',
                    link.fall),
                action(Icons.sos_rounded, 'Hold the band button',
                    'Sends an SOS at once', link.holdButton),
                action(
                  Icons.touch_app_rounded,
                  'Fall, then press the button',
                  'The wearer cancels on the band after 3 seconds',
                  () {
                    link.fall();
                    Future<void>.delayed(
                        const Duration(seconds: 3), link.pressButton);
                  },
                ),
                action(
                  link.sensorOk
                      ? Icons.sensors_off_rounded
                      : Icons.sensors_rounded,
                  link.sensorOk ? 'Break the sensor' : 'Repair the sensor',
                  'The motion sensor stops or starts working',
                  () => link.sensorOk = !link.sensorOk,
                ),
                action(Icons.bluetooth_disabled_rounded, 'Walk out of range',
                    'The Bluetooth connection drops', link.goOutOfRange),
              ] else
                action(Icons.bluetooth_connected_rounded, 'Come back in range',
                    'The band connects again', link.comeBack),
            ],
          );
        },
      ),
    );
  }
}
