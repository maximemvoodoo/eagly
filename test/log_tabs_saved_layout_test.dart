import 'dart:convert';

import 'package:eagly/data/device.dart';
import 'package:eagly/features/logs/data/models/log_filters.dart';
import 'package:eagly/features/logs/data/models/log_framework.dart';
import 'package:eagly/features/logs/data/models/log_level.dart';
import 'package:eagly/features/logs/data/models/log_tabs_snapshot.dart';
import 'package:eagly/services/preferences_service.dart';
import 'package:eagly/session/device_session_controller.dart';
import 'package:eagly/session/workspace_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/session_test_support.dart';

/// Log tabs saved with View → Save Layout, the header buttons that act on
/// every tab, and the gridlines preference.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  // Disconnected, so activating a session starts no capture.
  final android = Device(
    'emulator-5554',
    'offline',
    platform: DevicePlatform.android,
  );

  DeviceSessionController createSession([WorkspaceLayoutMemory? memory]) {
    final session = DeviceSessionController(
      device: android,
      service: FakeSessionService(android),
      layoutMemory: memory ?? WorkspaceLayoutMemory(),
    );
    addTearDown(session.dispose);
    return session;
  }

  final filters = LogFilters.fromTerms(
    level: LogLevel.warning,
    messageTerms: [
      FilterTerm('timeout'),
      FilterTerm(r'^HTTP \d+', mode: FilterMatchMode.regex, negate: true),
    ],
    rawTerms: const [],
    packageTerms: [FilterTerm('com.example.app', mode: FilterMatchMode.exact)],
    pidTidTerms: const [],
    tagTerms: [FilterTerm('Unity')],
    maxAge: const Duration(minutes: 5),
    frameworks: {LogFramework.unity},
    excludedFrameworks: {LogFramework.flutter},
  );

  group('snapshot JSON', () {
    test('settings and filters survive a round trip', () {
      final settings = PreferencesService.defaultTabSettings.copyWith(
        wrapText: true,
        autoScroll: false,
        selectedLogLevel: LogLevel.warning,
        logLinesLimit: 25000,
        hiddenColumns: {'pid', 'tid'},
        columnWidths: {'tag': 140.0},
        collapseRepeats: false,
        messageMaxLines: 3,
        richText: false,
      );
      final snapshot = LogTabsSnapshot(
        tabs: [
          LogTabSnapshot(name: 'Game', settings: settings, filters: filters),
          LogTabSnapshot(
            settings: PreferencesService.defaultTabSettings,
            filters: LogFilters.empty(LogLevel.verbose),
          ),
        ],
        selectedIndex: 1,
        sideBySide: true,
      );

      // Through a string, as the preference stores it.
      final read = LogTabsSnapshot.fromJson(
        jsonDecode(jsonEncode(snapshot.toJson())),
      )!;

      expect(read.selectedIndex, 1);
      expect(read.sideBySide, isTrue);
      expect(read.tabs.map((t) => t.name), ['Game', null]);
      final s = read.tabs.first.settings;
      expect(s.wrapText, isTrue);
      expect(s.autoScroll, isFalse);
      expect(s.selectedLogLevel, LogLevel.warning);
      expect(s.logLinesLimit, 25000);
      expect(s.hiddenColumns, {'pid', 'tid'});
      expect(s.columnWidths, {'tag': 140.0});
      expect(s.collapseRepeats, isFalse);
      expect(s.messageMaxLines, 3);
      expect(s.richText, isFalse);

      final f = read.tabs.first.filters;
      expect(_describe(f), _describe(filters));
      expect(f.messageTerms[1].mode, FilterMatchMode.regex);
      expect(f.messageTerms[1].negate, isTrue);
      expect(f.packageTerms.single.mode, FilterMatchMode.exact);
      expect(f.maxAge, const Duration(minutes: 5));
      expect(f.frameworks, {LogFramework.unity});
      expect(f.excludedFrameworks, {LogFramework.flutter});
    });

    test('unreadable values fall back instead of failing', () {
      expect(LogTabsSnapshot.fromJson(null), isNull);
      expect(LogTabsSnapshot.fromJson({'tabs': []}), isNull);

      final read = LogTabsSnapshot.fromJson({
        'tabs': [
          {
            'name': 42,
            'settings': {'wrapText': 'yes', 'messageMaxLines': -1},
            'filters': {
              'message': [
                {'value': 'ok', 'mode': 'nonsense'},
                {'mode': 'regex'},
              ],
              'frameworks': ['flutter', 'not-a-framework'],
            },
          },
          'not a tab',
        ],
        'selected': 7,
      })!;

      expect(read.tabs, hasLength(1));
      expect(read.selectedIndex, 0);
      final tab = read.tabs.single;
      expect(tab.name, isNull);
      expect(tab.settings.wrapText, isFalse);
      expect(tab.settings.messageMaxLines, 0);
      expect(tab.filters.messageTerms.single.value, 'ok');
      expect(tab.filters.messageTerms.single.mode, FilterMatchMode.contains);
      expect(tab.filters.frameworks, {LogFramework.flutter});
    });
  });

  group('restoring with the saved layout', () {
    test('a device opening with the saved layout gets the tabs back', () {
      final source = createSession().logSessionManager;
      source.addLiveTab();
      source.renameTab(1, 'Network');
      source.tabs[1]
        ..applyFilters(filters)
        ..setWrapText(true)
        ..setMessageMaxLines(2);
      source.selectTab(1);
      source.toggleSideBySide();

      final memory = WorkspaceLayoutMemory();
      final layout = WorkspaceLayout(memory: memory)..show(WorkspacePane.logs);
      addTearDown(layout.dispose);
      memory
        ..saved = layout.root
        ..savedLogTabs = source.snapshot();

      final session = createSession(memory)..activate();
      final manager = session.logSessionManager;

      expect(manager.tabs.length, 2);
      expect(manager.labelFor(0), 'Logs');
      expect(manager.labelFor(1), 'Network');
      expect(manager.selectedIndex, 1);
      expect(manager.sideBySide, isTrue);
      final restored = manager.tabs[1];
      expect(_describe(restored.filter.state), _describe(filters));
      expect(restored.selectedLogLevel, LogLevel.warning);
      expect(restored.wrapText, isTrue);
      expect(restored.messageMaxLines, 2);
      expect(manager.tabs[0].wrapText, isFalse);
    });

    test('without a saved layout the tabs are not restored', () {
      final memory = WorkspaceLayoutMemory()
        ..savedLogTabs = LogTabsSnapshot(
          tabs: [
            for (final name in ['A', 'B'])
              LogTabSnapshot(
                name: name,
                settings: PreferencesService.defaultTabSettings,
                filters: LogFilters.empty(LogLevel.verbose),
              ),
          ],
        );

      final session = createSession(memory)..activate();
      final manager = session.logSessionManager;
      expect(manager.tabs.length, 1);
    });

    test('the persisted memory keeps the tabs in preferences', () {
      final snapshot = LogTabsSnapshot(
        tabs: [
          LogTabSnapshot(
            name: 'Kept',
            settings: PreferencesService.defaultTabSettings,
            filters: filters,
          ),
        ],
      );
      WorkspaceLayoutMemory.persisted().savedLogTabs = snapshot;
      expect(PreferencesService.savedLogTabs, isNotNull);

      final read = WorkspaceLayoutMemory.persisted().savedLogTabs!;
      expect(read.tabs.single.name, 'Kept');
      expect(_describe(read.tabs.single.filters), _describe(filters));

      WorkspaceLayoutMemory.persisted().savedLogTabs = null;
      expect(PreferencesService.savedLogTabs, isNull);
    });
  });

  group('header buttons act on every tab', () {
    test('view options reach all open tabs', () {
      final manager = createSession().logSessionManager;
      manager
        ..addLiveTab()
        ..addLiveTab();

      manager
        ..setWrapTextForAll(true)
        ..setAutoScrollForAll(false)
        ..setCollapseRepeatsForAll(false)
        ..setMessageMaxLinesForAll(5)
        ..setRichTextForAll(false);

      for (final tab in manager.tabs) {
        expect(tab.wrapText, isTrue);
        expect(tab.autoScroll, isFalse);
        expect(tab.collapseRepeats, isFalse);
        expect(tab.messageMaxLines, 5);
        expect(tab.richText, isFalse);
      }
    });
  });

  test('gridlines are on by default and can be turned off', () {
    expect(PreferencesService.logGridlines, isTrue);
    PreferencesService.logGridlines = false;
    expect(PreferencesService.logGridlinesListenable.value, isFalse);
    expect(PreferencesService.logGridlines, isFalse);
  });
}

/// Everything a filter holds, in the filter bar's typed syntax.
String _describe(LogFilters f) =>
    '${f.level.code} ${LogFilters.compose(f, defaultLevel: LogLevel.unknown, isIos: false)}';
