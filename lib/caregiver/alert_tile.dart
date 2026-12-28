import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../app/ui.dart';
import '../models/alert_model.dart';
import '../utils/date_time_helper.dart';
import 'alert_detail_screen.dart';

IconData alertIcon(AlertType type) => switch (type) {
      AlertType.fall => Icons.personal_injury_rounded,
      AlertType.sos => Icons.sos_rounded,
      AlertType.unknown => Icons.notification_important_rounded,
    };

/// One alert in a list. An alert that needs attention can't be missed.
class AlertTile extends StatelessWidget {
  const AlertTile({super.key, required this.alert});
  final AlertModel alert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cloud = AppServices.of(context).cloud!.caregiver;
    final who = cloud.wearer(alert.wearerId)?.displayName ?? 'Wearer';
    final urgent = alert.needsAttention;
    final ink = urgent ? Colors.white : theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        color: urgent ? SignalColors.sos : null,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => AlertDetailScreen(
                wearerId: alert.wearerId, alertId: alert.id),
          ),
        ),
        child: Row(
          children: [
            Icon(alertIcon(alert.type), size: 34, color: ink),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$who: ${alert.title}',
                      style: theme.textTheme.titleMedium?.copyWith(color: ink)),
                  const SizedBox(height: 2),
                  Text(
                    alert.status == AlertStatus.acknowledged &&
                            alert.acknowledgedBy != null
                        ? 'Acknowledged by ${alert.acknowledgedBy}'
                        : alert.statusLabel,
                    style: TextStyle(
                        color: ink,
                        fontWeight:
                            urgent ? FontWeight.w700 : FontWeight.w400),
                  ),
                  Text(
                    urgent
                        ? DateTimeHelper.timeAgo(alert.time)
                        : DateTimeHelper.formatDateTime(alert.time),
                    style: TextStyle(
                      color: urgent
                          ? Colors.white
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: ink),
          ],
        ),
      ),
    );
  }
}
