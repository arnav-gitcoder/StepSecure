import 'package:material_ui/material_ui.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../alarm_controller.dart';
import '../alert_messages.dart';

/// Covers the whole app while an alarm is active and closes when it ends.
class AlarmRoute extends PageRouteBuilder<void> {
  AlarmRoute()
      : super(
          pageBuilder: (_, _, _) => const AlarmScreen(),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
          transitionDuration: const Duration(milliseconds: 180),
          reverseTransitionDuration: const Duration(milliseconds: 120),
        );
}

class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key});

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> {
  late final AppServices _services = AppServices.of(context);
  AlarmController get _alarm => _services.session.alarm;
  bool _listening = false;
  bool _leaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_listening) return;
    _listening = true;
    _alarm.addListener(_onAlarm);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onAlarm());
  }

  @override
  void dispose() {
    _alarm.removeListener(_onAlarm);
    super.dispose();
  }

  void _onAlarm() {
    if (_alarm.active || _leaving || !mounted) return;
    _leaving = true;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        // Leaving must be a choice, not an accidental back swipe.
        canPop: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([_alarm, _services.cloud?.wearer]),
          builder: (context, _) => AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            color: _alarm.phase == AlarmPhase.countdown
                ? SignalColors.fall
                : SignalColors.sos,
            child: Material(
              type: MaterialType.transparency,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: DefaultTextStyle.merge(
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 18),
                              textAlign: TextAlign.center,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: _content(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  List<Widget> _content(BuildContext context) => [
        if (_alarm.isDemo) ...[
          const Center(child: _Tag('DEMO: nothing is sent')),
          const SizedBox(height: 20),
        ],
        if (!_alarm.isDemo && !_services.session.phone.isReal) ...[
          const Center(child: _Tag('PREVIEW: no SMS is really sent')),
          const SizedBox(height: 20),
        ],
        ...switch (_alarm.phase) {
          AlarmPhase.countdown => _countdown(),
          AlarmPhase.sending => _sending(),
          AlarmPhase.sent => _sent(),
          AlarmPhase.idle => const <Widget>[],
        },
      ];

  Widget _title(String text) => Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: const TextStyle(
              fontSize: 34, fontWeight: FontWeight.w800, height: 1.15),
        ),
      );

  List<Widget> _countdown() => [
        _title('Did you fall?'),
        const SizedBox(height: 8),
        const Text('Your contacts will be alerted in'),
        const SizedBox(height: 20),
        Center(
          child: SizedBox.square(
            dimension: 190,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: _alarm.secondsLeft / AlarmController.countdownSeconds,
                  strokeWidth: 12,
                  color: Colors.white,
                  backgroundColor: Colors.white24,
                ),
                Center(
                  child: Semantics(
                    label: '${_alarm.secondsLeft} seconds',
                    excludeSemantics: true,
                    child: Text(
                      '${_alarm.secondsLeft}',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                          fontSize: 92, fontWeight: FontWeight.w800, height: 1),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        _BigButton(label: "I'm OK", onPressed: _alarm.cancelFromPhone),
        if (!_alarm.isDemo) ...[
          const SizedBox(height: 14),
          _BigButton(
            label: 'I need help now',
            quiet: true,
            onPressed: _alarm.sos,
          ),
        ],
      ];

  List<Widget> _sending() => [
        const Center(
          child: SizedBox.square(
            dimension: 72,
            child:
                CircularProgressIndicator(strokeWidth: 8, color: Colors.white),
          ),
        ),
        const SizedBox(height: 24),
        _title(_alarm.isDemo ? 'Alerting your contacts' : _sendingTitle),
        const SizedBox(height: 20),
        _Deliveries(alarm: _alarm),
        const SizedBox(height: 28),
        _BigButton(
          label: 'Cancel, false alarm',
          onPressed: _alarm.cancelFromPhone,
        ),
      ];

  String get _sendingTitle => _alarm.kind == AlarmKind.sos
      ? 'Sending your SOS'
      : 'Alerting your contacts';

  List<Widget> _sent() {
    final total = _alarm.total;
    final reached = _alarm.reached;
    final by = _services.cloud?.wearer.acknowledgedBy;
    final caregivers = _services.cloud?.wearer.caregivers.length ?? 0;
    return [
      Icon(
        _alarm.isDemo || reached > 0
            ? Icons.mark_chat_read_rounded
            : Icons.error_outline_rounded,
        size: 72,
        color: Colors.white,
      ),
      const SizedBox(height: 16),
      _title(
        _alarm.isDemo
            ? 'Demo finished'
            : total == 0
                ? 'No SMS was sent'
                : 'Alert sent to $reached of $total '
                    '${total == 1 ? 'contact' : 'contacts'}',
      ),
      const SizedBox(height: 10),
      if (_alarm.isDemo)
        const Text('In a real alarm, each contact now gets an SMS with '
            'your location.')
      else ...[
        if (total == 0)
          const Text('You have no emergency contacts. If you need help, call '
              'your local emergency number now.')
        else if (reached == 0)
          const Text('No message went out. If you need help, call your local '
              'emergency number now.')
        else
          Text(_alarm.locationFound
              ? 'The message includes your location.'
              : "Your location wasn't available, so the message says so."),
        if (_alarm.retrying && reached < total) ...[
          const SizedBox(height: 6),
          const Text('Trying the failed messages again shortly.'),
        ],
        if (by != null) ...[
          const SizedBox(height: 16),
          Center(child: _Tag('$by has seen your alert')),
        ] else if (caregivers > 0) ...[
          const SizedBox(height: 6),
          Text('Also shared with $caregivers '
              '${caregivers == 1 ? 'caregiver' : 'caregivers'} in the app.'),
        ],
        const SizedBox(height: 20),
        _Deliveries(alarm: _alarm),
      ],
      const SizedBox(height: 28),
      if (!_alarm.isDemo) ...[
        _BigButton(
          label: "I'm OK, it was a false alarm",
          onPressed: _alarm.cancelFromPhone,
        ),
        const SizedBox(height: 14),
      ],
      _BigButton(
        label: 'Close',
        quiet: !_alarm.isDemo,
        onPressed: _alarm.close,
      ),
    ];
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: const TextStyle(
              color: Color(0xFF2A1217), fontWeight: FontWeight.w700),
        ),
      );
}

class _Deliveries extends StatelessWidget {
  const _Deliveries({required this.alarm});
  final AlarmController alarm;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final d in alarm.deliveries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      d.contact.name,
                      textAlign: TextAlign.left,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    alarm.isDemo
                        ? 'not contacted'
                        : switch (d.state) {
                            DeliveryState.waiting => 'waiting',
                            DeliveryState.sent => 'SMS sent',
                            DeliveryState.failed => 'SMS failed',
                          },
                  ),
                ],
              ),
            ),
        ],
      );
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.label,
    required this.onPressed,
    this.quiet = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    const size = Size(double.infinity, 72);
    const text = TextStyle(
        fontFamily: 'Atkinson', fontSize: 22, fontWeight: FontWeight.w800);
    return quiet
        ? OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              textStyle: text,
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white, width: 2),
            ),
            child: Text(label, textAlign: TextAlign.center),
          )
        : FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              minimumSize: size,
              textStyle: text,
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF2A1217),
            ),
            child: Text(label, textAlign: TextAlign.center),
          );
  }
}
