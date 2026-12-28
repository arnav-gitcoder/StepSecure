import 'package:material_ui/material_ui.dart';

import '../app/ui.dart';

/// The frame around the sign-in, register and verify screens.
class AccountPage extends StatelessWidget {
  const AccountPage({
    super.key,
    required this.title,
    required this.text,
    required this.children,
    this.onBack,
  });

  final String title;
  final String text;
  final List<Widget> children;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: onBack == null ? null : BackButton(onPressed: onBack),
        ),
        body: PageBody(
          maxWidth: 480,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: BrandMark(size: 56),
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(title,
                  style: Theme.of(context).textTheme.headlineMedium),
            ),
            const SizedBox(height: 6),
            Text(text),
            const SizedBox(height: 28),
            ...children,
          ],
        ),
      );
}

/// A password box with a show/hide button.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.validator,
    this.enabled = true,
    this.isNew = false,
    this.helper,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String>? validator;
  final bool enabled;
  final bool isNew;
  final String? helper;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: _hidden,
        enabled: widget.enabled,
        validator: widget.validator,
        autofillHints: [
          widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
        ],
        textInputAction: widget.onSubmitted == null
            ? TextInputAction.next
            : TextInputAction.done,
        onFieldSubmitted:
            widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          prefixIcon: const Icon(Icons.lock_outline_rounded),
          suffixIcon: IconButton(
            tooltip: _hidden ? 'Show password' : 'Hide password',
            icon: Icon(_hidden
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined),
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );
}
