import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/ui.dart';
import 'login_screen.dart';
import 'verify_email_screen.dart';

/// Shows [builder] only to someone signed in with a verified email, and the
/// right account screen to everyone else. It reacts to sign-out, expired
/// sessions and verification by itself, so no screen has to navigate.
class AccountGate extends StatelessWidget {
  const AccountGate({
    super.key,
    required this.reason,
    required this.builder,
    this.onBack,
  });

  final String reason;
  final WidgetBuilder builder;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final cloud = AppServices.of(context).cloud;
    if (cloud == null) {
      return Scaffold(
        appBar: AppBar(
          leading: onBack == null ? null : BackButton(onPressed: onBack),
        ),
        body: const PageBody(children: [
          Notice(
            icon: Icons.cloud_off_rounded,
            title: "Accounts aren't available",
            text: "The app's online part couldn't start. Close StepSecure "
                'and open it again. SOS and fall alerts by SMS still work.',
          ),
        ]),
      );
    }
    return StreamBuilder<User?>(
      stream: cloud.auth.userChanges,
      initialData: cloud.auth.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user == null) return LoginScreen(reason: reason, onBack: onBack);
        if (!user.emailVerified) {
          return VerifyEmailScreen(email: user.email ?? '');
        }
        return builder(context);
      },
    );
  }
}
