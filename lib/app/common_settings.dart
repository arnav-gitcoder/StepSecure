import 'package:material_ui/material_ui.dart';

import '../account/account_page.dart';
import '../account/auth_service.dart';
import '../config/app_config.dart';
import 'services.dart';
import 'ui.dart';

/// Settings that both kinds of user have.

class ThemeSetting extends StatelessWidget {
  const ThemeSetting({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppServices.of(context);
    return ValueListenableBuilder(
      valueListenable: services.themeMode,
      builder: (context, mode, _) => SizedBox(
        width: double.infinity,
        child: SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.system, label: Text('Phone')),
          ],
          selected: {mode},
          onSelectionChanged: (s) => services.setTheme(s.first),
        ),
      ),
    );
  }
}

class AboutTiles extends StatelessWidget {
  const AboutTiles({super.key});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy and limits'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline_rounded),
            title: const Text('StepSecure ${AppConfig.version}'),
            subtitle: const Text('Open-source licences'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'StepSecure',
              applicationVersion: AppConfig.version,
            ),
          ),
        ],
      );
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const List<(String, String)> _parts = [
    (
      'What stays on the wearer\'s phone',
      'Settings, emergency contacts and the activity list. Location is read '
          'only during an alert or a test SMS, and goes only into the SMS.'
    ),
    (
      'What linked caregivers can see',
      'The wearer\'s name, whether the band is working, its battery, the type '
          'and time of each alert, how many SMS went out, and the emergency '
          'contacts. Never the location. The wearer chooses who is linked and '
          'can remove them at any time.'
    ),
    (
      'Where it is stored',
      'In Google Firebase, only if the wearer linked a caregiver. Alerts can\'t '
          'be edited or deleted one by one. Deleting the account removes them '
          'all.'
    ),
    (
      'What StepSecure can\'t promise',
      'It is a safety aid, not a medical device. The band can miss a fall or '
          'report one that didn\'t happen. An alert needs a charged phone and '
          'band, Bluetooth, and mobile signal and credit for the SMS. '
          'StepSecure never contacts emergency services.'
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Privacy and limits')),
        body: PageBody(
          children: [
            for (final (title, text) in _parts) ...[
              SectionTitle(title),
              Text(text),
            ],
          ],
        ),
      );
}

/// Sign out and delete account, for whoever is signed in.
class AccountTiles extends StatefulWidget {
  const AccountTiles({super.key, this.onGone});

  /// Called after signing out or deleting the account.
  final VoidCallback? onGone;

  @override
  State<AccountTiles> createState() => _AccountTilesState();
}

class _AccountTilesState extends State<AccountTiles> {
  bool _busy = false;

  Future<void> _signOut() async {
    final services = AppServices.of(context);
    if (!await confirm(
      context,
      title: 'Sign out?',
      text: services.role.value == PhoneRole.wearer
          ? 'Caregivers will stop getting alerts in their app. SMS to your '
              'emergency contacts still works.'
          : 'This phone will stop showing alerts.',
      action: 'Sign out',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    await services.signOut();
    if (mounted) setState(() => _busy = false);
    widget.onGone?.call();
  }

  Future<void> _delete() async {
    final services = AppServices.of(context);
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteAccountDialog(services: services),
    );
    if (deleted == true) widget.onGone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final cloud = AppServices.of(context).cloud;
    final canDelete = cloud?.service.available ?? false;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.logout_rounded),
          title: const Text('Sign out'),
          subtitle: Text(cloud?.auth.currentUser?.email ?? ''),
          enabled: !_busy,
          onTap: _signOut,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.delete_forever_outlined),
          title: const Text('Delete account'),
          subtitle: Text(canDelete
              ? 'Removes your account and everything stored online'
              : 'Not available: this version has no online service set up'),
          enabled: canDelete && !_busy,
          onTap: _delete,
        ),
      ],
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.services});
  final AppServices services;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final auth = AuthService.instance;
    final withPassword = auth.usesPassword;
    if (withPassword && _password.text.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await auth.confirmIdentity(
          password: withPassword ? _password.text : null);
      if (ok) {
        await widget.services.cloud!.service.deleteAccount();
        await widget.services.signOut();
        if (mounted) Navigator.pop(context, true);
        return;
      }
    } catch (e) {
      _error = auth.friendlyError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('This removes your account, your alert history and '
                  'every link with other people. It can\'t be undone.'),
              if (AuthService.instance.usesPassword) ...[
                const SizedBox(height: 16),
                PasswordField(
                  controller: _password,
                  label: 'Your password',
                  enabled: !_busy,
                  onSubmitted: _delete,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Keep my account'),
          ),
          FilledButton(
            onPressed: _busy ? null : _delete,
            child: Text(_busy ? 'Deleting' : 'Delete'),
          ),
        ],
      );
}
