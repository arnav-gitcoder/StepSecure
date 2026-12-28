import 'package:material_ui/material_ui.dart';

import '../../app/services.dart';
import '../../app/ui.dart';
import '../wearer_session.dart';
import 'band_setup_screen.dart';
import 'contacts_screen.dart';
import 'protection_banner.dart';
import 'wearer_home.dart';

/// First run: everything an alert needs, as a list that ticks itself off.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  late final AppServices _services = AppServices.of(context);
  WearerSession get _session => _services.session;
  late final _name =
      TextEditingController(text: _session.store.wearerName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => _services.setRole(null)),
        ),
        body: ListenableBuilder(
          listenable: _session,
          builder: (context, _) {
            final store = _session.store;
            final named = store.wearerName.isNotEmpty;
            final allowed = _session.permissions.canAlert;
            final located = _session.permissions.location;
            final people = store.contacts.length;
            final ready = named && allowed && people > 0;
            return PageBody(
              children: [
                Semantics(
                  header: true,
                  child: Text('Set up your alerts',
                      style: Theme.of(context).textTheme.headlineMedium),
                ),
                const SizedBox(height: 6),
                const Text('Do these once, with the person who wears the '
                    'band.'),
                const SizedBox(height: 24),
                _Step(
                  done: named,
                  title: "The wearer's name",
                  child: TextField(
                    controller: _name,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (v) => store.wearerName = v,
                    decoration: const InputDecoration(
                      labelText: 'Name',
                      helperText: 'Your contacts see this name in the SMS',
                      counterText: '',
                    ),
                  ),
                ),
                _Step(
                  done: allowed && located,
                  title: 'Permissions',
                  text: allowed && !located
                      ? "Location is off, so the SMS can't say where you are."
                      : 'SMS to alert people, nearby devices for the band, '
                          'location for the message, and notifications for '
                          'the alarm. Location is only read during an alert '
                          'or a test.',
                  action: allowed && located ? null : 'Allow access',
                  onAction: () => fixPermissions(context),
                ),
                _Step(
                  done: people > 0,
                  title: 'Emergency contacts',
                  text: people == 0
                      ? 'Who should get an SMS?'
                      : '$people added',
                  action: people == 0 ? 'Add contact' : 'Change',
                  onAction: () => openScreen(context,
                      people == 0 ? const ContactForm() : const ContactsScreen()),
                ),
                _Step(
                  done: store.bandId != null,
                  title: 'The band (can wait)',
                  text: store.bandId == null
                      ? "Without a band, SOS works but falls aren't detected."
                      : store.bandName,
                  action: store.bandId == null ? 'Connect a band' : null,
                  onAction: () => openScreen(context, const BandSetupScreen()),
                ),
                const SizedBox(height: 12),
                BusyButton(
                  label: 'Start using StepSecure',
                  onPressed: ready ? () => store.setupDone = true : null,
                ),
                if (!ready) ...[
                  const SizedBox(height: 10),
                  Text(
                    'First finish the name, permissions and one contact.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            );
          },
        ),
      );
}

class _Step extends StatelessWidget {
  const _Step({
    required this.done,
    required this.title,
    this.text,
    this.action,
    this.onAction,
    this.child,
  });

  final bool done;
  final String title;
  final String? text;
  final String? action;
  final VoidCallback? onAction;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              done ? Icons.check_circle_rounded : Icons.circle_outlined,
              semanticLabel: done ? 'Done' : 'Not done',
              color: done ? theme.colorScheme.primary : theme.colorScheme.outline,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  if (text != null) ...[
                    const SizedBox(height: 4),
                    Text(text!),
                  ],
                  if (child != null) ...[
                    const SizedBox(height: 12),
                    // Its own item for screen readers, apart from the title.
                    Semantics(container: true, child: child),
                  ],
                  if (action != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: onAction, child: Text(action!)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
