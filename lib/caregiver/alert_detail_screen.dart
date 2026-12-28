import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../app/ui.dart';
import '../models/alert_model.dart';
import '../utils/data_error_helper.dart';
import '../utils/date_time_helper.dart';
import 'alert_tile.dart';
import 'contact_calls.dart';

/// One alert, live: it changes here as soon as anyone acts on it.
class AlertDetailScreen extends StatefulWidget {
  const AlertDetailScreen({
    super.key,
    required this.wearerId,
    required this.alertId,
  });

  final String wearerId;
  final String alertId;

  @override
  State<AlertDetailScreen> createState() => _AlertDetailScreenState();
}

class _AlertDetailScreenState extends State<AlertDetailScreen> {
  bool _busy = false;

  Future<void> _acknowledge(AlertModel alert) async {
    setState(() => _busy = true);
    try {
      final first =
          await AppServices.of(context).cloud!.caregiver.acknowledge(alert);
      if (mounted) {
        showMessage(
          context,
          first
              ? 'Acknowledged. The wearer and other caregivers can see it.'
              : 'This alert was already dealt with.',
        );
      }
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          e is TimeoutException || DataErrorHelper.isNetworkProblem(e)
              ? "Not acknowledged: can't reach the server. Try again."
              : DataErrorHelper.friendlyMessage(e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = AppServices.of(context).cloud!.caregiver;
    return Scaffold(
      appBar: AppBar(title: const Text('Alert')),
      body: ListenableBuilder(
        listenable: cloud,
        builder: (context, _) {
          final wearer = cloud.wearer(widget.wearerId);
          final alert = wearer?.alerts
              .where((a) => a.id == widget.alertId)
              .firstOrNull;
          if (alert == null) {
            final loading = !cloud.loaded ||
                (wearer != null && !wearer.alertsLoaded);
            return PageBody(children: [
              if (loading)
                const LoadingPanels()
              else
                const Notice(
                  icon: Icons.search_off_rounded,
                  title: "This alert isn't available",
                  text: 'You may no longer be linked with this person.',
                ),
            ]);
          }
          return PageBody(children: _content(alert, wearer!.displayName));
        },
      ),
    );
  }

  List<Widget> _content(AlertModel alert, String who) {
    final theme = Theme.of(context);
    final urgent = alert.needsAttention;
    final ink = urgent ? Colors.white : theme.colorScheme.onSurface;
    return [
      Panel(
        color: urgent ? SignalColors.sos : null,
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(alertIcon(alert.type), size: 44, color: ink),
            const SizedBox(height: 12),
            Text(alert.title,
                style: theme.textTheme.headlineMedium?.copyWith(color: ink)),
            Text(who,
                style: theme.textTheme.titleLarge?.copyWith(color: ink)),
            const SizedBox(height: 8),
            Text(
              '${DateTimeHelper.formatDateTime(alert.time)} '
              '(${DateTimeHelper.timeAgo(alert.time)})',
              style: TextStyle(color: ink),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (urgent) ...[
        BusyButton(
          label: "I'm dealing with this",
          icon: Icons.check_rounded,
          busy: _busy,
          onPressed: () => _acknowledge(alert),
        ),
        const SizedBox(height: 10),
        const Text('This tells the wearer and the other caregivers. It does '
            'not call anyone.'),
      ],
      const SectionTitle('What we know'),
      _Fact(switch (alert.status) {
        AlertStatus.pending => 'Nobody has acknowledged it yet.',
        AlertStatus.acknowledged =>
          'Acknowledged by ${alert.acknowledgedBy ?? 'a caregiver'}'
              '${_at(alert.acknowledgedAt)}.',
        AlertStatus.cancelled =>
          'The wearer said it was a false alarm${_at(alert.cancelledAt)}.',
      }),
      _Fact('${alert.smsLabel}.'),
      const _Fact('Their location is in the SMS to the emergency contacts. '
          'StepSecure does not store it online.'),
      const SectionTitle('Call someone'),
      ContactCalls(wearerId: widget.wearerId),
    ];
  }

  String _at(DateTime? time) =>
      time == null ? '' : ' on ${DateTimeHelper.formatDateTime(time)}';
}

class _Fact extends StatelessWidget {
  const _Fact(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text),
      );
}
