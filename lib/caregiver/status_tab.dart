import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../app/ui.dart';
import '../cloud/caregiver_cloud.dart';
import '../models/wearer_status.dart';
import '../utils/data_error_helper.dart';
import '../utils/date_time_helper.dart';
import 'add_wearer_screen.dart';
import 'alert_tile.dart';
import 'wearer_detail_screen.dart';

void openAddWearer(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const AddWearerScreen()),
    );

/// How everyone is doing right now.
class StatusTab extends StatefulWidget {
  const StatusTab({super.key, required this.onOpenAlerts});
  final VoidCallback onOpenAlerts;

  @override
  State<StatusTab> createState() => _StatusTabState();
}

class _StatusTabState extends State<StatusTab> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    // "5 min ago" and "no report" change by themselves, without new data.
    _clock = Timer.periodic(
        const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cloud = AppServices.of(context).cloud!.caregiver;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        if (!cloud.loaded) {
          return const PageBody(children: [LoadingPanels()]);
        }
        if (cloud.error != null) {
          return PageBody(children: [
            Notice(
              icon: Icons.cloud_off_rounded,
              title: "Couldn't load the people you look after",
              text: DataErrorHelper.friendlyMessage(cloud.error!),
              action: 'Try again',
              onAction: cloud.retry,
            ),
          ]);
        }
        final wearers = cloud.wearers;
        if (wearers.isEmpty) {
          return PageBody(children: [
            Notice(
              icon: Icons.person_add_alt_1_rounded,
              title: 'Link with the person you look after',
              text: 'On their phone, open Settings, then "Share with a '
                  'caregiver", and create a code.',
              action: 'Enter a code',
              onAction: () => openAddWearer(context),
            ),
          ]);
        }
        final open = cloud.openAlerts;
        return PageBody(
          children: [
            for (final a in open.take(3)) AlertTile(alert: a),
            if (open.length > 3)
              TextButton(
                onPressed: widget.onOpenAlerts,
                child: Text('See all ${open.length} open alerts'),
              ),
            for (final w in wearers) WearerCard(wearer: w),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openAddWearer(context),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Add someone else'),
            ),
          ],
        );
      },
    );
  }
}

class WearerCard extends StatelessWidget {
  const WearerCard({super.key, required this.wearer, this.link = true});
  final WatchedWearer wearer;

  /// Whether tapping opens the wearer's page.
  final bool link;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final now = DateTime.now();
    final status = wearer.status;
    final health = status?.healthAt(now) ?? BandHealth.unknown;
    final (color, ink, icon) = switch (health) {
      BandHealth.monitoring => (
          SignalColors.ok,
          Colors.white,
          Icons.shield_rounded
        ),
      BandHealth.problem || BandHealth.silent => (
          SignalColors.warning,
          SignalColors.onWarning,
          Icons.gpp_maybe_rounded
        ),
      BandHealth.unknown => (
          cs.surfaceContainerHigh,
          cs.onSurface,
          Icons.hourglass_empty_rounded
        ),
    };
    final seen = status?.lastSeen;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        padding: EdgeInsets.zero,
        onTap: link
            ? () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => WearerDetailScreen(wearerId: wearer.id)),
                )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: color,
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Icon(icon, size: 36, color: ink),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(wearer.displayName,
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(color: ink)),
                        Text(
                          wearer.error != null
                              ? DataErrorHelper.friendlyMessage(wearer.error!)
                              : status?.describe(now) ??
                                  'No report from the phone yet',
                          style: TextStyle(color: ink),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
              child: Wrap(
                spacing: 20,
                runSpacing: 4,
                children: [
                  Text(seen == null
                      ? 'Last report: none'
                      : 'Last report: ${DateTimeHelper.timeAgo(seen)}'),
                  if (status?.batteryPercent != null)
                    Text('Band battery: ${status!.batteryPercent}%'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
