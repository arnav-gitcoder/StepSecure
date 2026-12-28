import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../cloud/caregiver_cloud.dart';
import '../cloud/push.dart';
import 'alert_detail_screen.dart';
import 'alerts_tab.dart';
import 'caregiver_settings_tab.dart';
import 'history_tab.dart';
import 'status_tab.dart';

/// The caregiver's app: Status, Alerts, History and Settings, as in the
/// navigation diagram of the project report.
class CaregiverShell extends StatefulWidget {
  const CaregiverShell({super.key});

  @override
  State<CaregiverShell> createState() => _CaregiverShellState();
}

class _CaregiverShellState extends State<CaregiverShell> {
  late final Cloud _services = AppServices.of(context).cloud!;
  CaregiverCloud get _cloud => _services.caregiver;
  StreamSubscription<RemoteMessage>? _openedSub;
  int _tab = 0;
  Set<String>? _seen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _cloud
        ..addListener(_onCloud)
        ..start();
      unawaited(_startPush());
    });
  }

  @override
  void dispose() {
    _cloud.removeListener(_onCloud);
    _openedSub?.cancel();
    super.dispose();
  }

  Future<void> _startPush() async {
    if (!PushRegistration.supported) return;
    _openedSub = FirebaseMessaging.onMessageOpenedApp.listen(_open);
    // Set when tapping a notification started the app.
    final first = await FirebaseMessaging.instance.getInitialMessage();
    if (first != null) _open(first);
    await _services.push.startIfWanted();
  }

  void _open(RemoteMessage message) {
    final wearer = message.data['wearerId'];
    final alert = message.data['alertId'];
    if (!mounted || wearer is! String || alert is! String) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AlertDetailScreen(wearerId: wearer, alertId: alert),
      ),
    );
  }

  /// Vibrates and beeps for an alert that arrives while the app is open. A
  /// push notification isn't shown then.
  void _onCloud() {
    if (!_cloud.alertsLoaded) return;
    final open = {for (final a in _cloud.openAlerts) a.id};
    final seen = _seen;
    _seen = {...?seen, ...open};
    if (seen != null && open.difference(seen).isNotEmpty) {
      HapticFeedback.vibrate();
      SystemSound.play(SystemSoundType.alert);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _cloud,
        builder: (context, _) {
          final open = _cloud.openAlerts.length;
          final items = [
            ('Status', Icons.shield_outlined, Icons.shield_rounded),
            (
              'Alerts',
              Icons.notifications_outlined,
              Icons.notifications_rounded
            ),
            ('History', Icons.history_rounded, Icons.history_rounded),
            ('Settings', Icons.settings_outlined, Icons.settings_rounded),
          ];
          Widget icon(int i, IconData data) => Badge(
                isLabelVisible: i == 1 && open > 0,
                backgroundColor: SignalColors.sos,
                textColor: Colors.white,
                label: Text('$open'),
                child: Icon(data),
              );
          final body = IndexedStack(
            index: _tab,
            children: [
              StatusTab(onOpenAlerts: () => setState(() => _tab = 1)),
              const AlertsTab(),
              const HistoryTab(),
              const CaregiverSettingsTab(),
            ],
          );
          final wide = MediaQuery.sizeOf(context).width >= 720;
          return PopScope(
            // Back goes to Status first, then leaves the app.
            canPop: _tab == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) setState(() => _tab = 0);
            },
            child: Scaffold(
              appBar: AppBar(
                title: Text(_tab == 0 ? 'StepSecure' : items[_tab].$1),
              ),
              body: wide
                  ? Row(
                      children: [
                        NavigationRail(
                          selectedIndex: _tab,
                          onDestinationSelected: (i) =>
                              setState(() => _tab = i),
                          labelType: NavigationRailLabelType.all,
                          destinations: [
                            for (final (i, item) in items.indexed)
                              NavigationRailDestination(
                                icon: icon(i, item.$2),
                                selectedIcon: icon(i, item.$3),
                                label: Text(item.$1),
                              ),
                          ],
                        ),
                        Expanded(child: body),
                      ],
                    )
                  : body,
              bottomNavigationBar: wide
                  ? null
                  : NavigationBar(
                      selectedIndex: _tab,
                      onDestinationSelected: (i) => setState(() => _tab = i),
                      destinations: [
                        for (final (i, item) in items.indexed)
                          NavigationDestination(
                            icon: icon(i, item.$2),
                            selectedIcon: icon(i, item.$3),
                            label: item.$1,
                          ),
                      ],
                    ),
            ),
          );
        },
      );
}
