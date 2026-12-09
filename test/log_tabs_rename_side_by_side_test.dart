import 'package:eagly/data/device.dart';
import 'package:eagly/features/logs/presentation/components/log_side_by_side.dart';
import 'package:eagly/features/logs/presentation/components/log_tab_strip.dart';
import 'package:eagly/presentation/components/split_handle.dart';
import 'package:eagly/presentation/theme/app_theme.dart';
import 'package:eagly/services/preferences_service.dart';
import 'package:eagly/session/device_session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/session_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  DeviceSessionController makeSession({bool disposeInTearDown = true}) {
    final device = Device(
      'emulator-5554',
      'device',
      platform: DevicePlatform.android,
    );
    final session = DeviceSessionController(
      device: device,
      service: FakeSessionService(device),
    );
    if (disposeInTearDown) addTearDown(session.dispose);
    return session;
  }

  group('renaming', () {
    test('a name replaces the default label; blank gives it back', () {
      final manager = makeSession().logSessionManager;
      manager.addLiveTab();
      expect(manager.labelFor(1), 'Logs 2');

      manager.renameTab(1, '  Checkout flow ');
      expect(manager.labelFor(1), 'Checkout flow');
      expect(manager.defaultLabelFor(1), 'Logs 2');

      manager.renameTab(1, '   ');
      expect(manager.labelFor(1), 'Logs 2');
    });

    test('the name follows its tab when an earlier tab closes', () {
      final manager = makeSession().logSessionManager;
      manager
        ..addLiveTab()
        ..addLiveTab();
      manager.renameTab(2, 'Third');
      manager.closeTab(1);
      expect(manager.labelFor(1), 'Third');
    });

    testWidgets('a double-click on a tab opens the rename dialog', (
      tester,
    ) async {
      final session = makeSession(disposeInTearDown: false);
      final manager = session.logSessionManager;
      manager.addLiveTab();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(body: LogTabStrip(logManager: manager)),
        ),
      );

      await tester.tap(find.text('Logs 2'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Logs 2'));
      await tester.pumpAndSettle();

      final field = find.byKey(const ValueKey('log-tab-name-field'));
      expect(field, findsOneWidget);
      await tester.enterText(field, 'Login');
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();

      expect(manager.labelFor(1), 'Login');
      expect(find.text('Login'), findsOneWidget);
      await _disposeLiveCapture(tester, session);
    });

    testWidgets('two slow clicks only select the tab', (tester) async {
      final session = makeSession(disposeInTearDown: false);
      final manager = session.logSessionManager;
      manager.addLiveTab();
      var now = DateTime(2026, 12, 9, 10);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: LogTabStrip(logManager: manager, now: () => now),
          ),
        ),
      );
      await tester.tap(find.text('Logs'));
      await tester.pump();
      now = now.add(LogTabStrip.doubleClickTimeout * 2);
      await tester.tap(find.text('Logs'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('log-tab-name-field')), findsNothing);
      expect(manager.selectedIndex, 0);
      await _disposeLiveCapture(tester, session);
    });
  });

  group('side by side', () {
    test('needs two tabs and turns off when closing leaves one', () {
      final manager = makeSession().logSessionManager;
      manager.toggleSideBySide();
      expect(manager.showsSideBySide, isFalse);

      manager.addLiveTab();
      manager.toggleSideBySide();
      expect(manager.showsSideBySide, isTrue);

      manager.closeTab(1);
      expect(manager.sideBySide, isFalse);
      expect(manager.showsSideBySide, isFalse);
    });

    testWidgets('columns share the width and resize from the handle', (
      tester,
    ) async {
      const keys = [ValueKey('a'), ValueKey('b')];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 407,
              child: LogSideBySide(
                keys: keys,
                columnBuilder: (context, i) =>
                    Text('column $i', key: ValueKey('content-$i')),
              ),
            ),
          ),
        ),
      );

      double widthOf(Key key) => tester.getSize(find.byKey(key)).width;
      expect(widthOf(keys[0]), 200);
      expect(widthOf(keys[1]), 200);

      await tester.drag(find.byType(SplitHandle), const Offset(80, 0));
      await tester.pump();
      expect(widthOf(keys[0]), greaterThan(240));
      expect(widthOf(keys[0]) + widthOf(keys[1]), lessThanOrEqualTo(400));
    });
  });
}

/// Stops the capture timers a second live tab starts, inside the test, so
/// none is left pending when it ends.
Future<void> _disposeLiveCapture(
  WidgetTester tester,
  DeviceSessionController session,
) async {
  await tester.pumpWidget(const SizedBox());
  session.dispose();
  await tester.pump(const Duration(seconds: 1));
}
