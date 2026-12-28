import 'package:material_ui/material_ui.dart';

import '../app/common_settings.dart';
import '../app/services.dart';
import '../app/ui.dart';
import '../cloud/push.dart';
import 'status_tab.dart';

class CaregiverSettingsTab extends StatelessWidget {
  const CaregiverSettingsTab({super.key});

  Future<void> _changeRole(BuildContext context) async {
    final services = AppServices.of(context);
    if (await confirm(
      context,
      title: 'Stop using this phone as a caregiver?',
      text: 'This phone stops showing alerts. You stay linked, and can come '
          'back at any time.',
      action: 'Stop',
    )) {
      await services.setRole(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppServices.of(context);
    final push = services.cloud!.push;
    return PageBody(
      children: [
        ListenableBuilder(
          listenable: push,
          builder: (context, _) {
            final on = push.state == PushState.on;
            return SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Alert notifications'),
              subtitle: Text(switch (push.state) {
                PushState.on => 'On, also when StepSecure is closed',
                PushState.off => 'Off. You only see alerts in the open app',
                PushState.denied => 'Blocked. Allow notifications for '
                    'StepSecure in the phone settings, then switch this on',
                PushState.unavailable => 'Not available in this version. '
                    'Keep the app open to see alerts',
              }),
              value: on,
              onChanged: push.state == PushState.unavailable
                  ? null
                  : push.setWanted,
            );
          },
        ),
        const SizedBox(height: 8),
        const Text('Notifications need internet and can arrive late. Ask to '
            'be added as an emergency contact too, so you also get the SMS.'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_add_alt_1_rounded),
          title: const Text('Add someone to look after'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => openAddWearer(context),
        ),
        const SectionTitle('Appearance'),
        const ThemeSetting(),
        const SectionTitle('Your account'),
        const AccountTiles(),
        const SectionTitle('This phone'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.swap_horiz_rounded),
          title: const Text('Change who this phone is for'),
          onTap: () => _changeRole(context),
        ),
        const AboutTiles(),
      ],
    );
  }
}
