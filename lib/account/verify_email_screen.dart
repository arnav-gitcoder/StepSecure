import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/services.dart';
import '../app/ui.dart';
import 'account_page.dart';
import 'auth_service.dart';

/// Waits for the person to open the link in their email. The account gate
/// moves on by itself once the address is verified.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key, required this.email});
  final String email;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  static const int _cooldownSeconds = 30;

  Timer? _poll;
  Timer? _cooldownTimer;
  int _cooldown = 0;
  bool _checking = false;
  bool _inFlight = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // The link is often opened on another device.
    _poll = Timer.periodic(
        const Duration(seconds: 4), (_) => _check(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool silent = false}) async {
    if (_inFlight) return;
    _inFlight = true;
    if (!silent) setState(() => _checking = true);
    final cloud = AppServices.of(context).cloud;
    final verified = await AuthService.instance.refreshEmailVerified();
    if (verified == true) cloud?.wearer.refreshUser();
    _inFlight = false;
    if (!mounted || silent) return;
    setState(() => _checking = false);
    if (verified == true) return;
    showMessage(
      context,
      verified == null
          ? "Can't reach the server. Check your connection and try again."
          : "Your email isn't verified yet. Open the link we sent you.",
    );
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    try {
      await AuthService.instance.sendEmailVerification();
      if (!mounted) return;
      showMessage(context, 'Email sent.');
      setState(() => _cooldown = _cooldownSeconds);
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() => _cooldown--);
        if (_cooldown <= 0) timer.cancel();
      });
    } catch (e) {
      if (mounted) {
        showMessage(context, AuthService.instance.friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => AccountPage(
        title: 'Verify your email',
        text: 'We sent a link to ${widget.email}. Open it, then come back '
            "here. If you can't find the email, check your spam folder.",
        children: [
          BusyButton(
            label: "I've opened the link",
            busy: _checking,
            onPressed: _check,
          ),
          const SizedBox(height: 12),
          BusyButton(
            label: _cooldown > 0
                ? 'Send it again in $_cooldown s'
                : 'Send it again',
            outlined: true,
            busy: _sending,
            onPressed: _cooldown > 0 ? null : _resend,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: AuthService.instance.signOut,
            child: const Text('Use a different account'),
          ),
        ],
      );
}
