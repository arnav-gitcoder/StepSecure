import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import '../app/ui.dart';
import '../utils/validators.dart';
import 'account_page.dart';
import 'auth_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _register() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = _name.text.trim();
      final user = await AuthService.instance.signUpWithEmail(
        email: _email.text,
        password: _password.text,
        displayName: name,
      );
      if (user != null) unawaited(_saveProfile(user.uid, name));
      // The account gate underneath now shows "verify your email".
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _error = AuthService.instance.friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The account already exists, so a failed profile save must not look like
  /// a failed sign-up. The name is also stored on the account itself.
  static Future<void> _saveProfile(String uid, String name) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'displayName': name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Profile not saved: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AccountPage(
      title: 'Create an account',
      text: 'The person you link with sees your name.',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  maxLength: 60,
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Enter your name'
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Your name',
                    counterText: '',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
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
                  enabled: !_busy,
                  isNew: true,
                  helper: Validators.passwordHint,
                  validator: Validators.newPassword,
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _repeat,
                  label: 'Repeat the password',
                  enabled: !_busy,
                  isNew: true,
                  validator: (v) => v == _password.text
                      ? null
                      : "The two passwords don't match",
                  onSubmitted: _register,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (_error != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(_error!,
                style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 12),
        ],
        BusyButton(
            label: 'Create account', busy: _busy, onPressed: _register),
      ],
    );
  }
}
