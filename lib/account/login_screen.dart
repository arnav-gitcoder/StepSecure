import 'package:material_ui/material_ui.dart';

import '../app/ui.dart';
import '../utils/validators.dart';
import 'account_page.dart';
import 'auth_service.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.reason, this.onBack});

  /// Why the person is being asked to sign in.
  final String reason;
  final VoidCallback? onBack;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum _Task { login, google, reset }

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Task? _task;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Runs one request at a time and shows what went wrong, if anything.
  Future<void> _run(_Task task, Future<void> Function() work) async {
    if (_task != null) return;
    setState(() {
      _task = task;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) {
        setState(() => _error = AuthService.instance.friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _task = null);
    }
  }

  void _login() {
    if (!_form.currentState!.validate()) return;
    _run(
      _Task.login,
      () => AuthService.instance
          .signInWithEmail(email: _email.text, password: _password.text),
    );
  }

  void _reset() {
    final problem = Validators.email(_email.text);
    if (problem != null) {
      setState(() => _error = 'Enter your email address above first.');
      return;
    }
    _run(_Task.reset, () async {
      final email = _email.text.trim();
      await AuthService.instance.sendPasswordReset(email);
      if (!mounted) return;
      // The same words whether or not the account exists, so this screen
      // can't be used to find out who is registered.
      showMessage(
        context,
        'If there is an account for $email, a reset link is on its way. '
        'Check your spam folder too.',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final busy = _task != null;
    return AccountPage(
      title: 'Sign in',
      text: widget.reason,
      onBack: widget.onBack,
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _email,
                  enabled: !busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  validator: Validators.email,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _password,
                  label: 'Password',
                  enabled: !busy,
                  validator: (v) =>
                      (v ?? '').isEmpty ? 'Enter your password' : null,
                  onSubmitted: _login,
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: busy ? null : _reset,
            child: Text(
                _task == _Task.reset ? 'Sending link' : 'Forgot password?'),
          ),
        ),
        if (_error != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(_error!,
                style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 12),
        ],
        BusyButton(
          label: 'Sign in',
          busy: _task == _Task.login,
          onPressed: busy ? null : _login,
        ),
        const SizedBox(height: 12),
        BusyButton(
          label: 'Continue with Google',
          outlined: true,
          busy: _task == _Task.google,
          onPressed: busy
              ? null
              : () =>
                  _run(_Task.google, AuthService.instance.signInWithGoogle),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('New to StepSecure?'),
            TextButton(
              onPressed: busy
                  ? null
                  : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => const RegisterScreen()),
                      ),
              child: const Text('Create an account'),
            ),
          ],
        ),
      ],
    );
  }
}
