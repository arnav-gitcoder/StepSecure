import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/account_gate.dart';
import '../caregiver/caregiver_shell.dart';
import '../wearer/screens/alarm_screen.dart';
import '../wearer/screens/setup_screen.dart';
import '../wearer/screens/wearer_home.dart';
import 'role_screen.dart';
import 'services.dart';
import 'theme.dart';

class StepSecureApp extends StatefulWidget {
  const StepSecureApp({super.key, required this.services});
  final AppServices services;

  @override
  State<StepSecureApp> createState() => _StepSecureAppState();
}

class _StepSecureAppState extends State<StepSecureApp>
    with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  bool _alarmOpen = false;

  AppServices get _services => widget.services;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _services.session.alarm.addListener(_onAlarm);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onAlarm());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _services.session.alarm.removeListener(_onAlarm);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permissions may have been changed in the phone's settings.
    if (state == AppLifecycleState.resumed) {
      unawaited(_services.session.refreshPermissions());
    }
  }

  /// The alarm covers whatever screen is open, and closes by itself.
  void _onAlarm() {
    if (!_services.session.alarm.active || _alarmOpen) return;
    _alarmOpen = true;
    _navigator.currentState?.push(AlarmRoute()).whenComplete(() {
      _alarmOpen = false;
      // A new alarm can start while the old screen is still closing.
      _onAlarm();
    });
  }

  @override
  Widget build(BuildContext context) => ServicesScope(
        services: _services,
        child: ValueListenableBuilder<ThemeMode>(
          valueListenable: _services.themeMode,
          builder: (context, mode, _) => MaterialApp(
            title: 'StepSecure',
            debugShowCheckedModeBanner: false,
            navigatorKey: _navigator,
            themeMode: mode,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: const _Home(),
          ),
        ),
      );
}

class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) {
    final services = AppServices.of(context);
    final store = services.session.store;
    return ListenableBuilder(
      listenable: Listenable.merge([services.role, store]),
      builder: (context, _) => switch (services.role.value) {
        null => const RoleScreen(),
        PhoneRole.wearer =>
          store.setupDone ? const WearerHome() : const SetupScreen(),
        PhoneRole.caregiver => AccountGate(
            reason: 'Sign in to see the people you look after.',
            onBack: () => services.setRole(null),
            builder: (_) => const CaregiverShell(),
          ),
      },
    );
  }
}
