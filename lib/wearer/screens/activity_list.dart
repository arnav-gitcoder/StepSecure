import 'package:material_ui/material_ui.dart';

import '../../app/ui.dart';
import '../../utils/date_time_helper.dart';
import '../activity_log.dart';
import 'wearer_home.dart';

class ActivityList extends StatelessWidget {
  const ActivityList({super.key, required this.log, this.limit});
  final ActivityLog log;

  /// How many entries to show before "See all". Null shows everything.
  final int? limit;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: log,
        builder: (context, _) {
          final all = log.entries;
          final shown = limit == null ? all : all.take(limit!).toList();
          final cs = Theme.of(context).colorScheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (limit != null)
                SectionTitle(
                  'Activity',
                  trailing: all.length > shown.length
                      ? TextButton(
                          onPressed: () =>
                              openScreen(context, ActivityScreen(log: log)),
                          child: const Text('See all'),
                        )
                      : null,
                ),
              if (all.isEmpty)
                Text('Nothing yet. Alerts and band events show up here.',
                    style: TextStyle(color: cs.onSurfaceVariant)),
              for (final e in shown)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: MediaQuery.textScalerOf(context).scale(76),
                        child: Text(
                          DateTimeHelper.shortTime(e.time),
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          e.text,
                          style: TextStyle(
                            fontWeight:
                                e.important ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key, required this.log});
  final ActivityLog log;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Activity'),
          actions: [
            IconButton(
              tooltip: 'Clear activity',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (await confirm(
                  context,
                  title: 'Clear the activity list?',
                  text: 'This removes it from this phone. Alerts that '
                      'caregivers can see are not affected.',
                  action: 'Clear',
                )) {
                  log.clear();
                }
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: PageBody(children: [ActivityList(log: log)]),
      );
}
