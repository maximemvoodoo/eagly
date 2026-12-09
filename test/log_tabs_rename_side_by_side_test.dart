import 'package:eagly/data/device.dart';
import 'package:eagly/features/logs/presentation/components/log_side_by_side.dart';
import 'package:eagly/features/logs/presentation/components/log_tab_strip.dart';
import 'package:eagly/presentation/components/split_handle.dart';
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

  DeviceSessionController makeSession() {
    final device = Device(
      'emulator-5554',
      'device',
      platform: DevicePlatform.android,
    );
    final session = DeviceSessionController(
      device: device,
      service: FakeSessionService(device),
    );
    addTearDown(session.dispose);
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
      final manager = makeSession().logSessionManager;
      manager.addLiveTab();
      await tester.pumpWidget(
        MaterialApp(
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
    });

    testWidgets('two slow clicks only select the tab', (tester) async {
      final manager = makeSession().logSessionManager;
      manager.addLiveTab();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LogTabStrip(logManager: manager)),
        ),
      );
      await tester.tap(find.text('Logs'));
      await tester.pump(LogTabStrip.doubleClickTimeout * 2);
      await tester.tap(find.text('Logs'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('log-tab-name-field')), findsNothing);
      expect(manager.selectedIndex, 0);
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
              width: 807,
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
      expect(widthOf(keys[0]), 400);
      expect(widthOf(keys[1]), 400);

      await tester.drag(find.byType(SplitHandle), const Offset(100, 0));
      await tester.pump();
      expect(widthOf(keys[0]), greaterThan(450));
      expect(widthOf(keys[0]) + widthOf(keys[1]), lessThanOrEqualTo(800));
    });
  });
}
