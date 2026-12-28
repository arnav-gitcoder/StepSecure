import 'package:material_ui/material_ui.dart';

import '../../app/common_settings.dart';
import '../../app/services.dart';
import '../../app/ui.dart';
import '../wearer_session.dart';
import 'band_setup_screen.dart';
import 'caregivers_screen.dart';
import 'protection_banner.dart';
import 'wearer_home.dart';

class WearerSettingsScreen extends StatefulWidget {
  const WearerSettingsScreen({super.key});

  @override
  State<WearerSettingsScreen> createState() => _WearerSettingsScreenState();
}

class _WearerSettingsScreenState extends State<WearerSettingsScreen> {
  late final AppServices _services = AppServices.of(context);
  WearerSession get _session => _services.session;
  late final _name = TextEditingController(text: _session.store.wearerName);
  bool _testing = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    final count = _session.store.contacts.length;
    if (!await confirm(
      context,
      title: 'Send a test SMS?',
      text: 'Your $count ${count == 1 ? 'contact gets' : 'contacts get'} a '
          'message marked TEST with your location. Your network may charge '
          'for it.',
      action: 'Send test',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _testing = true);
    final result = await _session.sendTestSms();
    if (!mounted) return;
    setState(() => _testing = false);
    showMessage(context,
        'Test SMS sent to ${result.reached} of ${result.total} contacts.');
  }

  Future<void> _forgetBand() async {
    if (await confirm(
      context,
      title: 'Forget ${_session.store.bandName}?',
      text: "Falls won't be detected until you connect a band again.",
      action: 'Forget',
    )) {
      await _session.forgetBand();
    }
  }

  Future<void> _changeRole() async {
    if (!await confirm(
      context,
      title: 'Stop using this phone for the wearer?',
      text: 'Fall and SOS alerts stop on this phone. Your contacts and '
          'settings are kept.',
      action: 'Stop',
    )) {
      return;
    }
    if (!mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    await _services.setRole(null);
  }

  Future<void> _erase() async {
    if (!await confirm(
      context,
      title: 'Erase everything on this phone?',
      text: 'This removes the name, contacts, band and activity list, and '
          'fall alerts stop. It can\'t be undone.',
      action: 'Erase',
    )) {
      return;
    }
    if (!mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    await _services.setRole(null);
    await _session.store.eraseAll();
    _session.log.clear();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListenableBuilder(
          listenable: _session,
          builder: (context, _) {
            final store = _session.store;
            final p = _session.permissions;
            final none = store.contacts.isEmpty;
            return PageBody(
              children: [
                TextField(
                  controller: _name,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (v) => store.wearerName = v,
                  decoration: const InputDecoration(
                    labelText: "Wearer's name (used in the SMS)",
                    counterText: '',
                  ),
                ),
                const SectionTitle('Alerts'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Call the first contact'),
                  subtitle: Text(p.phone
                      ? 'After the SMS, start a phone call to them'
                      : 'Needs the phone permission'),
                  value: store.callFirstContact,
                  onChanged: (on) async {
                    store.callFirstContact = on;
                    if (on && !p.phone) await _session.askPermissions();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Send a "false alarm" SMS'),
                  subtitle: const Text(
                      'If you cancel after the alert already went out'),
                  value: store.sendFalseAlarmSms,
                  onChanged: (on) => store.sendFalseAlarmSms = on,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.sms_outlined),
                  title: const Text('Send a test SMS'),
                  subtitle: Text(none
                      ? 'Add an emergency contact first'
                      : 'A message marked TEST to all contacts'),
                  enabled: !none && !_testing,
                  trailing: _testing
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 3))
                      : null,
                  onTap: _test,
                ),
                const SectionTitle('Caregivers'),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.favorite_outline_rounded),
                  title: const Text('Share with a caregiver'),
                  subtitle: const Text(
                      'They get your alerts in the app, over the internet'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openScreen(context, const CaregiversScreen()),
                ),
                const SectionTitle('Band'),
                if (store.bandId == null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.watch_rounded),
                    title: const Text('Connect a band'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => openScreen(context, const BandSetupScreen()),
                  )
                else ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.watch_rounded),
                    title: Text(store.bandName),
                    subtitle: Text(store.bandId!),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.link_off_rounded),
                    title: const Text('Forget this band'),
                    subtitle: const Text('Before you switch to another one'),
                    onTap: _forgetBand,
                  ),
                ],
                const SectionTitle('Keep it running'),
                const Text('This phone sends the SMS, so it must stay on, '
                    'with Bluetooth on. Monitoring goes on when you close '
                    'StepSecure, but not after "Force stop". After the phone '
                    'restarts, open StepSecure once so that alerts can '
                    'include your location.'),
                const SizedBox(height: 8),
                _PermissionTile(
                  title: 'Battery use',
                  ok: p.unrestrictedBattery,
                  good: 'Not restricted',
                  bad: 'Android may stop StepSecure to save battery',
                  onFix: () async {
                    await _session.phone.requestIgnoreBatteryOptimisation();
                    await _session.refreshPermissions();
                  },
                ),
                _PermissionTile(
                  title: 'SMS and nearby devices',
                  ok: p.canAlert,
                  good: 'Allowed',
                  bad: "Needed for alerts, and not allowed yet",
                  onFix: () => fixPermissions(context),
                ),
                _PermissionTile(
                  title: 'Location',
                  ok: p.location,
                  good: 'Allowed while in use',
                  bad: "Off: the SMS can't say where you are",
                  onFix: () async {
                    await _session.askPermissions();
                    if (!_session.permissions.location) {
                      await _session.phone.openSystemSettings();
                    }
                  },
                ),
                _PermissionTile(
                  title: 'Notifications',
                  ok: p.notifications,
                  good: 'Allowed',
                  bad: "Off: you won't see the alarm on the lock screen",
                  onFix: () async {
                    await _session.askPermissions();
                    if (!_session.permissions.notifications) {
                      await _session.phone.openSystemSettings();
                    }
                  },
                ),
                const SectionTitle('Appearance'),
                const ThemeSetting(),
                const SectionTitle('This phone'),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: const Text('Change who this phone is for'),
                  onTap: _changeRole,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('Erase everything on this phone'),
                  onTap: _erase,
                ),
                const AboutTiles(),
              ],
            );
          },
        ),
      );
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.title,
    required this.ok,
    required this.good,
    required this.bad,
    required this.onFix,
  });

  final String title;
  final bool ok;
  final String good;
  final String bad;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
          color: ok ? null : Theme.of(context).colorScheme.error,
        ),
        title: Text(title),
        subtitle: Text(ok ? good : bad),
        trailing:
            ok ? null : TextButton(onPressed: onFix, child: const Text('Fix')),
      );
}
