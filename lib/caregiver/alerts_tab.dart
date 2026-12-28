import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/ui.dart';
import 'alert_tile.dart';

/// Alerts that nobody has dealt with yet.
class AlertsTab extends StatelessWidget {
  const AlertsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final cloud = AppServices.of(context).cloud!.caregiver;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final open = cloud.openAlerts;
        return PageBody(
          children: [
            if (!cloud.alertsLoaded)
              const LoadingPanels()
            else if (open.isEmpty)
              Notice(
                icon: Icons.notifications_none_rounded,
                title: 'No open alerts',
                text: cloud.wearers.isEmpty
                    ? 'Link with someone first. Their falls and SOS show up '
                        'here.'
                    : 'Falls and SOS show up here until someone '
                        'acknowledges them. Check Status to see whether '
                        'monitoring is working.',
              )
            else
              for (final a in open) AlertTile(alert: a),
          ],
        );
      },
    );
  }
}
