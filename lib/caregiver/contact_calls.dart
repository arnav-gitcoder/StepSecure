import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/services.dart';
import '../app/ui.dart';
import '../models/emergency_contact.dart';
import '../utils/data_error_helper.dart';

/// The wearer's emergency contacts, each with a call button.
class ContactCalls extends StatefulWidget {
  const ContactCalls({super.key, required this.wearerId});
  final String wearerId;

  @override
  State<ContactCalls> createState() => _ContactCallsState();
}

class _ContactCallsState extends State<ContactCalls> {
  late final Stream<List<EmergencyContact>> _contacts =
      AppServices.of(context).cloud!.caregiver.contacts(widget.wearerId);

  Future<void> _call(EmergencyContact contact) async {
    var opened = false;
    try {
      opened = await launchUrl(Uri(scheme: 'tel', path: contact.phone));
    } catch (_) {
      // No phone app, as on some tablets. Handled below.
    }
    if (!opened && mounted) {
      showMessage(context, "This device can't call. Dial ${contact.phone}.");
    }
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<EmergencyContact>>(
        stream: _contacts,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(DataErrorHelper.friendlyMessage(snapshot.error!));
          }
          final contacts = snapshot.data;
          if (contacts == null) return const LoadingPanels(count: 1);
          if (contacts.isEmpty) {
            return const Text('The wearer has no emergency contacts.');
          }
          return Column(
            children: [
              for (final c in contacts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.name),
                  subtitle: Text([
                    c.phone,
                    if (c.relation.isNotEmpty) c.relation,
                  ].join(', ')),
                  trailing: IconButton(
                    tooltip: 'Call ${c.name}',
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      fixedSize: const Size.square(48),
                    ),
                    icon: const Icon(Icons.call_rounded),
                    onPressed: () => _call(c),
                  ),
                ),
            ],
          );
        },
      );
}
