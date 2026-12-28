import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/ui.dart';
import '../models/alert_model.dart';
import '../utils/data_error_helper.dart';
import 'alert_tile.dart';

enum _Filter {
  all('All'),
  falls('Falls'),
  sos('SOS'),
  falseAlarms('False alarms');

  const _Filter(this.label);
  final String label;

  bool accepts(AlertModel a) => switch (this) {
        all => true,
        falls => a.type == AlertType.fall,
        sos => a.type == AlertType.sos,
        falseAlarms => a.status == AlertStatus.cancelled,
      };
}

/// Every alert, newest first.
class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  _Filter _filter = _Filter.all;
  bool _loadingMore = false;
  bool _atEnd = false;

  Future<void> _more() async {
    setState(() => _loadingMore = true);
    try {
      final any = await AppServices.of(context).cloud!.caregiver.loadOlder();
      if (mounted) setState(() => _atEnd = !any);
    } catch (e) {
      if (mounted) showMessage(context, DataErrorHelper.friendlyMessage(e));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = AppServices.of(context).cloud!.caregiver;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final shown = cloud.alerts.where(_filter.accepts).toList();
        final mayHaveMore = !_atEnd && cloud.canHaveOlder;
        return PageBody(
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in _Filter.values)
                  ChoiceChip(
                    label: Text(f.label),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (!cloud.alertsLoaded)
              const LoadingPanels()
            else if (shown.isEmpty)
              Notice(
                icon: Icons.history_rounded,
                title: 'Nothing here',
                text: _filter == _Filter.all
                    ? 'Past falls and SOS alerts will be listed here.'
                    : 'No alerts match this filter.',
              )
            else
              for (final a in shown) AlertTile(alert: a),
            if (mayHaveMore)
              BusyButton(
                label: 'Load older alerts',
                outlined: true,
                busy: _loadingMore,
                onPressed: _more,
              ),
          ],
        );
      },
    );
  }
}
