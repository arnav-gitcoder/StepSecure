import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../account/account_gate.dart';
import '../../app/common_settings.dart';
import '../../app/services.dart';
import '../../app/ui.dart';
import '../../cloud/invite_code.dart';
import '../../cloud/wearer_cloud.dart';
import '../../utils/data_error_helper.dart';

/// Where the wearer decides who can see their alerts in the app.
class CaregiversScreen extends StatelessWidget {
  const CaregiversScreen({super.key});

  @override
  Widget build(BuildContext context) => AccountGate(
        reason: 'An account lets caregivers get your alerts in their app. '
            'SMS alerts work without one.',
        onBack: () => Navigator.pop(context),
        builder: (_) => const _Caregivers(),
      );
}

class _Caregivers extends StatefulWidget {
  const _Caregivers();

  @override
  State<_Caregivers> createState() => _CaregiversState();
}

class _CaregiversState extends State<_Caregivers> {
  late final WearerCloud _cloud = AppServices.of(context).cloud!.wearer;
  ({String code, DateTime expires})? _invite;
  Timer? _tick;
  bool _busy = false;
  int _known = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _known = _cloud.caregivers.length;
      _cloud.addListener(_onCloud);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _cloud.removeListener(_onCloud);
    // An unused code shouldn't stay valid after leaving.
    final open = _invite;
    if (open != null) _cloud.cancelInvite(open.code);
    super.dispose();
  }

  void _onCloud() {
    final now = _cloud.caregivers.length;
    if (now > _known && _invite != null && mounted) {
      _tick?.cancel();
      setState(() => _invite = null);
      showMessage(context, 'Linked. They can see your alerts now.');
    }
    _known = now;
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      final invite = await _cloud.createInvite();
      if (!mounted) return;
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (DateTime.now().isAfter(invite.expires)) {
          _tick?.cancel();
          setState(() => _invite = null);
        } else {
          setState(() {});
        }
      });
      setState(() => _invite = invite);
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          e is TimeoutException
              ? "Can't reach the server. Check your connection and try again."
              : DataErrorHelper.friendlyMessage(e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(LinkedCaregiver caregiver) async {
    if (!await confirm(
      context,
      title: 'Remove ${caregiver.name}?',
      text: 'They lose access to your alerts, history and contacts at once.',
      action: 'Remove',
    )) {
      return;
    }
    try {
      await _cloud.removeCaregiver(caregiver.uid);
    } catch (e) {
      if (mounted) {
        showMessage(context,
            "Couldn't remove them. Check your connection and try again.");
      }
    }
  }

  String _left(DateTime expires) {
    final d = expires.difference(DateTime.now());
    final s = d.inSeconds.clamp(0, 3600);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invite = _invite;
    return Scaffold(
      appBar: AppBar(title: const Text('Caregivers')),
      body: ListenableBuilder(
        listenable: _cloud,
        builder: (context, _) {
          final people = _cloud.caregivers;
          return PageBody(
            children: [
              const Text('Caregivers see your falls and SOS, whether the band '
                  'is working, and your emergency contacts. They never see '
                  'your location here; that is only in the SMS.'),
              const SizedBox(height: 20),
              if (invite == null)
                BusyButton(
                  label: 'Create a code',
                  icon: Icons.add_link_rounded,
                  busy: _busy,
                  onPressed: _create,
                )
              else
                Panel(
                  child: Column(
                    children: [
                      const Text('On their phone they choose "I look after '
                          'someone", sign in, and enter:',
                          textAlign: TextAlign.center),
                      const SizedBox(height: 14),
                      FittedBox(
                        child: SelectableText(
                          InviteCode.display(invite.code),
                          semanticsLabel: invite.code.split('').join(' '),
                          style: theme.textTheme.headlineMedium
                              ?.copyWith(fontSize: 38, letterSpacing: 3),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Works once. Expires in ${_left(invite.expires)}'),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: invite.code));
                          if (context.mounted) {
                            showMessage(context, 'Code copied.');
                          }
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('Copy the code'),
                      ),
                    ],
                  ),
                ),
              const SectionTitle('Linked'),
              if (people.isEmpty)
                Text('Nobody yet.',
                    style:
                        TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              for (final c in people)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_rounded),
                  title: Text(c.name),
                  trailing: TextButton(
                    onPressed: () => _remove(c),
                    child: const Text('Remove'),
                  ),
                ),
              const SectionTitle('Your account'),
              const AccountTiles(),
            ],
          );
        },
      ),
    );
  }
}
