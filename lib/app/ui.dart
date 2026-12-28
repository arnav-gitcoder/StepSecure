import 'package:material_ui/material_ui.dart';

/// Small building blocks shared by every screen.

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Asks before something that is hard to undo.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// A scrolling page that stays readable on a tablet.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.children,
    this.maxWidth = 600,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 32),
  });

  final List<Widget> children;
  final double maxWidth;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Padding(
                padding: padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color ?? Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 10),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(text, style: Theme.of(context).textTheme.titleLarge),
              ),
            ),
            ?trailing,
          ],
        ),
      );
}

/// A full-width button that shows its own progress and can't be pressed
/// twice.
class BusyButton extends StatelessWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? Semantics(
            label: '$label, in progress',
            child: const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon), const SizedBox(width: 10)],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          );
    final action = busy ? null : onPressed;
    return SizedBox(
      width: double.infinity,
      child: outlined
          ? OutlinedButton(onPressed: action, child: child)
          : FilledButton(onPressed: action, child: child),
    );
  }
}

/// Used for "nothing here", "couldn't load" and "not available".
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, size: 52, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    );
  }
}

/// Grey shapes in the place of content that is still loading.
class LoadingPanels extends StatefulWidget {
  const LoadingPanels({super.key, this.count = 3});
  final int count;

  @override
  State<LoadingPanels> createState() => _LoadingPanelsState();
}

class _LoadingPanelsState extends State<LoadingPanels>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: FadeTransition(
          opacity: Tween<double>(begin: 1, end: 0.45).animate(_pulse),
          child: Column(
            children: [
              for (var i = 0; i < widget.count; i++)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Panel(child: SizedBox(height: 52)),
                ),
            ],
          ),
        ),
      );
}

/// The StepSecure mark: a shield with steps in it. The same drawing as the
/// app icon.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(size: Size.square(size), painter: _MarkPainter()),
      );
}

class _MarkPainter extends CustomPainter {
  static const Color _brand = Color(0xFFA3112D);

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(size.width * 0.26)),
      Paint()..color = _brand,
    );
    // The drawing is 24 units wide and fills 62% of the square.
    final unit = size.width * 0.62 / 24;
    canvas
      ..translate(size.width * 0.19, size.width * 0.19)
      ..scale(unit);
    final shield = Path()
      ..moveTo(12, 2)
      ..lineTo(20, 5)
      ..lineTo(20, 11.5)
      ..cubicTo(20, 16.6, 16.6, 20.9, 12, 22)
      ..cubicTo(7.4, 20.9, 4, 16.6, 4, 11.5)
      ..lineTo(4, 5)
      ..close();
    canvas.drawPath(shield, Paint()..color = Colors.white);
    final steps = Path()
      ..moveTo(7.8, 15.8)
      ..lineTo(10.6, 15.8)
      ..lineTo(10.6, 12.4)
      ..lineTo(13.4, 12.4)
      ..lineTo(13.4, 9)
      ..lineTo(16.2, 9);
    canvas.drawPath(
      steps,
      Paint()
        ..color = _brand
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}
