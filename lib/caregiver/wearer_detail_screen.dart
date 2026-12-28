import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/ui.dart';
import 'alert_tile.dart';
import 'contact_calls.dart';
import 'status_tab.dart';

/// Everything about one wearer.
class WearerDetailScreen extends StatelessWidget {
  const WearerDetailScreen({super.key, required this.wearerId});
  final String wearerId;

  Future<void> _unlink(BuildContext context, String name) async {
    final cloud = AppServices.of(context).cloud!.caregiver;
    if (!await confirm(
      context,
      title: 'Stop looking after $name?',
      text: 'You stop getting their alerts at once. To link again you need a '
          'new code.',
      action: 'Stop',
    )) {
      return;
    }
    try {
      await cloud.unlink(wearerId);
      if (context.mounted) Navigator.pop(context);
    } catch (_) {
      if (context.mounted) {
        showMessage(context,
            "Couldn't unlink. Check your connection and try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = AppServices.of(context).cloud!.caregiver;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final wearer = cloud.wearer(wearerId);
        if (wearer == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const PageBody(children: [
              Notice(
                icon: Icons.link_off_rounded,
                title: 'Not linked any more',
                text: 'Ask the wearer for a new code to link again.',
              ),
            ]),
          );
        }
        final recent = wearer.alerts.take(5).toList();
        return Scaffold(
          appBar: AppBar(title: Text(wearer.displayName)),
          body: PageBody(
            children: [
              WearerCard(wearer: wearer, link: false),
              const SectionTitle('Emergency contacts'),
              ContactCalls(wearerId: wearerId),
              const SectionTitle('Recent alerts'),
              if (recent.isEmpty) const Text('No alerts so far.'),
              for (final a in recent) AlertTile(alert: a),
              const SizedBox(height: 20),
              TextButton.icon(
                onPressed: () => _unlink(context, wearer.displayName),
                icon: const Icon(Icons.link_off_rounded),
                label: const Text('Stop looking after them'),
              ),
            ],
          ),
        );
      },
    );
  }
}
