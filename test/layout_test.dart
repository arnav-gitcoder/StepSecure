// Every wearer screen, on five screen sizes, with normal and doubled text, in
// both themes. Flutter fails a test when anything overflows.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepsecure_app/app/common_settings.dart';
import 'package:stepsecure_app/app/role_screen.dart';
import 'package:stepsecure_app/app/services.dart';
import 'package:stepsecure_app/app/theme.dart';
import 'package:stepsecure_app/models/emergency_contact.dart';
import 'package:stepsecure_app/wearer/screens/activity_list.dart';
import 'package:stepsecure_app/wearer/screens/alarm_screen.dart';
import 'package:stepsecure_app/wearer/screens/band_setup_screen.dart';
import 'package:stepsecure_app/wearer/screens/band_simulator_screen.dart';
import 'package:stepsecure_app/wearer/screens/contacts_screen.dart';
import 'package:stepsecure_app/wearer/screens/setup_screen.dart';
import 'package:stepsecure_app/wearer/screens/wearer_home.dart';
import 'package:stepsecure_app/wearer/screens/wearer_settings_screen.dart';
import 'package:stepsecure_app/wearer/band/band_link.dart';
import 'package:stepsecure_app/wearer/wearer_session.dart';

import 'support/fakes.dart';

const _sizes = {
  'small phone': Size(320, 568),
  'phone': Size(390, 844),
  'phone on its side': Size(844, 390),
  'tablet': Size(800, 1280),
  'tablet on its side': Size(1280, 800),
};

final Map<String, (Widget Function(AppServices), void Function(AppServices)?)>
    _screens = {
  'role': ((_) => const RoleScreen(), null),
  'setup': ((_) => const SetupScreen(), null),
  'home': ((_) => const WearerHome(), null),
  'contacts': ((_) => const ContactsScreen(), null),
  'contact form': (
    (s) => ContactForm(contact: s.session.store.contacts.first),
    null
  ),
  'band setup': ((_) => const BandSetupScreen(), null),
  'simulator': ((_) => const BandSimulatorScreen(), null),
  'settings': ((_) => const WearerSettingsScreen(), null),
  'activity': ((s) => ActivityScreen(log: s.session.log), null),
  'privacy': ((_) => const PrivacyScreen(), null),
  'countdown': (
    (_) => const AlarmScreen(),
    (s) => s.session.alarm.startDemo()
  ),
  'SOS sent': ((_) => const AlarmScreen(), (s) => s.session.alarm.sos()),
};

Future<AppServices> _services(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({'phone_role': 'wearer'});
  final prefs = await SharedPreferences.getInstance();
  final services =
      AppServices(prefs: prefs, phone: FakePhone(), cloud: null);
  final session = services.session;
  session.store
    ..wearerName = 'Asha'
    ..saveContact(const EmergencyContact(
        id: '',
        name: 'A person with a rather long full name',
        phone: ravi,
        relation: 'Neighbour on the second floor'));
  await tester.pump();
  await session.useBand(
    const FoundBand(id: WearerSession.simulatedBandId, name: 'Aura Band'),
    session.linkFor(simulated: true),
  );
  return services;
}

Future<void> _show(WidgetTester tester, AppServices services, Widget screen,
    {required Size size, required double text, required ThemeData theme}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ServicesScope(
    services: services,
    child: MaterialApp(
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
        child: screen,
      ),
    ),
  ));
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _finish(WidgetTester tester, AppServices services) async {
  await tester.pumpWidget(const SizedBox());
  services.session.alarm.cancelFromPhone();
  await services.session.stop();
  await tester.pump(const Duration(minutes: 5));
}

void main() {
  setUpAll(() async {
    final font = FontLoader('Atkinson')
      ..addFont(rootBundle
          .load('assets/fonts/AtkinsonHyperlegibleNext.ttf'));
    await font.load();
  });

  test('text colours are readable on every background', () {
    double contrast(Color a, Color b) {
      final [low, high] = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (high + 0.05) / (low + 0.05);
    }

    for (final cs in [AppTheme.dark.colorScheme, AppTheme.light.colorScheme]) {
      for (final ink in [cs.onSurface, cs.onSurfaceVariant, cs.primary, cs.error]) {
        for (final paper in [
          cs.surface,
          cs.surfaceContainer,
          cs.surfaceContainerHigh,
        ]) {
          expect(contrast(ink, paper), greaterThan(4.5), reason: '$ink $paper');
        }
      }
      expect(contrast(cs.onPrimary, cs.primary), greaterThan(4.5));
    }
    for (final signal in [
      SignalColors.ok,
      SignalColors.sos,
      SignalColors.fall,
    ]) {
      expect(contrast(Colors.white, signal), greaterThan(4.5));
    }
    expect(contrast(SignalColors.onWarning, SignalColors.warning),
        greaterThan(4.5));
  });

  for (final MapEntry(key: name, value: (build, before)) in _screens.entries) {
    testWidgets('$name fits every screen', (tester) async {
      final services = await _services(tester);
      before?.call(services);
      for (final MapEntry(key: device, value: size) in _sizes.entries) {
        for (final text in [1.0, 2.0]) {
          for (final theme in [AppTheme.dark, AppTheme.light]) {
            await _show(tester, services, build(services),
                size: size, text: text, theme: theme);
            expect(tester.takeException(), isNull,
                reason: '$name on a $device, text x$text');
          }
        }
      }
      await _finish(tester, services);
    });

    testWidgets('$name is accessible', (tester) async {
      final semantics = tester.ensureSemantics();
      final services = await _services(tester);
      before?.call(services);
      for (final theme in [AppTheme.dark, AppTheme.light]) {
        await _show(tester, services, build(services),
            size: const Size(390, 1600), text: 1, theme: theme);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        // Flutter's checker misreads text next to a text field's border: it
        // reported 1.3 for text that measures 8.3. "text colours" below
        // covers these two screens.
        if (name != 'setup' && name != 'contact form') {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
      }
      await _finish(tester, services);
      semantics.dispose();
    });
  }
}
