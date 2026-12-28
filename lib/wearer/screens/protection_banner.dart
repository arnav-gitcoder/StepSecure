import 'package:material_ui/material_ui.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../wearer_session.dart';
import 'band_setup_screen.dart';
import 'contacts_screen.dart';
import 'wearer_home.dart';

/// The most important line in the app: is this person being looked after?
/// Green only when everything needed for an alert is in place.
class ProtectionBanner extends StatelessWidget {
  const ProtectionBanner({super.key, required this.session});
  final WearerSession session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final p = session.protection;
          final ok = p == Protection.ok;
          final waiting = p == Protection.connecting;
          final cs = Theme.of(context).colorScheme;
          final (background, ink) = ok
              ? (SignalColors.ok, Colors.white)
              : waiting
                  ? (cs.surfaceContainerHigh, cs.onSurface)
                  : (SignalColors.warning, SignalColors.onWarning);
          final fix = _fix(context, p);

          return Semantics(
            liveRegion: true,
            container: true,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  if (waiting)
                    SizedBox.square(
                      dimension: 36,
                      child: CircularProgressIndicator(
                          strokeWidth: 4, color: ink),
                    )
                  else
                    Icon(
                      ok ? Icons.shield_rounded : Icons.gpp_maybe_rounded,
                      size: 44,
                      color: ink,
                    ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ok
                              ? 'All OK'
                              : waiting
                                  ? 'One moment'
                                  : 'Needs your attention',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(color: ink),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          WearerSession.describe(p, session.store.bandName),
                          style: TextStyle(color: ink, fontSize: 16),
                        ),
                        if (fix != null) ...[
                          const SizedBox(height: 12),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: ink,
                              foregroundColor: background,
                            ),
                            onPressed: fix.$2,
                            child: Text(fix.$1),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  (String, VoidCallback)? _fix(BuildContext context, Protection p) =>
      switch (p) {
        Protection.nobodyToAlert => (
            'Add a contact',
            () => openScreen(context, const ContactsScreen()),
          ),
        Protection.permissionNeeded => (
            'Allow access',
            () => fixPermissions(context),
          ),
        Protection.noBand => (
            'Connect a band',
            () => openScreen(context, const BandSetupScreen()),
          ),
        _ => null,
      };
}

/// Asks for what is missing. Android stops showing its question after two
/// refusals, and then only the settings page helps.
Future<void> fixPermissions(BuildContext context) async {
  final session = AppServices.of(context).session;
  await session.askPermissions();
  if (!session.permissions.canAlert) await session.phone.openSystemSettings();
}
