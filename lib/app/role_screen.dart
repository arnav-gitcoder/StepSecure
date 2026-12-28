import 'package:material_ui/material_ui.dart';

import 'services.dart';
import 'ui.dart';

/// The first screen: who is this phone for?
class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final services = AppServices.of(context);
    return Scaffold(
      body: SafeArea(
        child: PageBody(
          padding: const EdgeInsets.fromLTRB(20, 36, 20, 32),
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: BrandMark(),
            ),
            const SizedBox(height: 20),
            Text('StepSecure', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Who is this phone for?',
                style: theme.textTheme.headlineMedium),
            const SizedBox(height: 24),
            _RoleCard(
              icon: Icons.watch_rounded,
              title: 'I wear the band',
              text: 'This phone connects to the band and alerts your '
                  'emergency contacts by SMS. No account needed.',
              onTap: () => services.setRole(PhoneRole.wearer),
            ),
            const SizedBox(height: 14),
            _RoleCard(
              icon: Icons.favorite_rounded,
              title: 'I look after someone',
              text: 'See their alerts, history and band status here. '
                  'You need an account and a code from their phone.',
              onTap: () => services.setRole(PhoneRole.caregiver),
            ),
            const SizedBox(height: 28),
            Text(
              'StepSecure is a safety aid, not a medical device. It can miss '
              'a fall, and an SMS can fail. In an emergency, call your local '
              'emergency number.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: Panel(
        onTap: onTap,
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(icon, size: 36, color: theme.colorScheme.primary),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(text),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}
