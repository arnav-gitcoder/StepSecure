import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../app/services.dart';
import '../app/ui.dart';
import '../cloud/caregiver_cloud.dart';
import '../utils/data_error_helper.dart';

/// Links with a wearer, using the code from their phone.
class AddWearerScreen extends StatefulWidget {
  const AddWearerScreen({super.key});

  @override
  State<AddWearerScreen> createState() => _AddWearerScreenState();
}

class _AddWearerScreenState extends State<AddWearerScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name =
          await AppServices.of(context).cloud!.caregiver.redeem(_code.text);
      if (!mounted) return;
      showMessage(context, 'Linked with $name.');
      Navigator.pop(context);
      return;
    } on InviteException catch (e) {
      _error = e.message;
    } on TimeoutException {
      _error = "Can't reach the server. Check your connection and try again.";
    } catch (e) {
      _error = DataErrorHelper.friendlyMessage(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Enter a code')),
        body: PageBody(
          maxWidth: 480,
          children: [
            const Text('On the wearer\'s phone: Settings, "Share with a '
                'caregiver", "Create a code". The code works once and lasts '
                '15 minutes.'),
            const SizedBox(height: 20),
            TextField(
              controller: _code,
              enabled: !_busy,
              autofocus: true,
              autocorrect: false,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [LengthLimitingTextInputFormatter(11)],
              style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 3),
              onSubmitted: (_) => _link(),
              decoration:
                  InputDecoration(labelText: 'Code', errorText: _error),
            ),
            const SizedBox(height: 20),
            BusyButton(label: 'Link', busy: _busy, onPressed: _link),
          ],
        ),
      );
}
