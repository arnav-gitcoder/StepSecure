import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';

/// A big red button that must be held, so it isn't pressed by accident.
class SosButton extends StatefulWidget {
  const SosButton({super.key, required this.onFired});
  final VoidCallback onFired;

  static const Duration holdTime = Duration(milliseconds: 1500);

  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold =
      AnimationController(vsync: this, duration: SosButton.holdTime)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _fire();
        });
  bool _hint = false;

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _fire() {
    HapticFeedback.heavyImpact();
    _hold.reset();
    setState(() => _hint = false);
    widget.onFired();
  }

  void _down() {
    HapticFeedback.selectionClick();
    setState(() => _hint = false);
    _hold.forward();
  }

  void _up() {
    if (_hold.isAnimating) setState(() => _hint = true);
    _hold.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final size =
        (MediaQuery.sizeOf(context).shortestSide * 0.48).clamp(168.0, 240.0);
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'SOS. Alerts all your emergency contacts',
          // With a screen reader on, a double tap and hold fires at once.
          onLongPress: _fire,
          excludeSemantics: true,
          child: Listener(
            onPointerDown: (_) => _down(),
            onPointerUp: (_) => _up(),
            onPointerCancel: (_) => _up(),
            child: SizedBox.square(
              dimension: size + 28,
              child: AnimatedBuilder(
                animation: _hold,
                builder: (context, child) => Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.square(
                      dimension: size + 22,
                      child: CircularProgressIndicator(
                        value: _hold.value,
                        strokeWidth: 9,
                        color: cs.onSurface,
                        backgroundColor: cs.surfaceContainerHigh,
                      ),
                    ),
                    Transform.scale(
                      scale: 1 - _hold.value * 0.05,
                      child: child,
                    ),
                  ],
                ),
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: SignalColors.sos,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    'SOS',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.29,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _hint
              ? 'Keep holding until the ring is full'
              : 'Hold to send your location to all contacts',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: _hint ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
