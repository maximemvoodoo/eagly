import 'package:eagly/features/logs/presentation/components/log_row.dart';
import 'package:eagly/features/logs/presentation/components/log_viewer.dart';
import 'package:eagly/features/logs/services/log_message_display.dart';
import 'package:eagly/features/logs/services/log_parsers/logcat_parser.dart';
import 'package:eagly/presentation/theme/app_theme.dart';
import 'package:eagly/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A Unity line's call stack is drawn dimmed under its message.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  const debugLog =
      '<color=orange>Player</color> spawned\n'
      'UnityEngine.Debug:Log (object)\n'
      'Player:Start () (at Assets/Scripts/Player.cs:12)\n'
      '\n'
      '(Filename: ./Runtime/Export/Debug/Debug.bindings.h Line: 35)';

  group('callStackLine', () {
    test('finds the first frame after the message', () {
      expect(LogMessageDisplay.callStackLine(debugLog), 1);
      expect(
        LogMessageDisplay.callStackLine(
          'NullReferenceException: Object reference not set\n'
          '  at Player.Update () [0x00000] in <00000000>:0',
        ),
        1,
      );
      expect(
        LogMessageDisplay.callStackLine(
          'Two line\nmessage\nUnityEngine.Debug:LogWarning(Object)',
        ),
        2,
      );
      expect(
        LogMessageDisplay.callStackLine(
          'Loaded\n(Filename: ./Runtime/Export/Debug/Debug.bindings.h Line: 35)',
        ),
        1,
      );
    });

    test('a message without a stack, or a frame-like first line, has none', () {
      expect(LogMessageDisplay.callStackLine('Just a line'), isNull);
      expect(LogMessageDisplay.callStackLine('Score: 12\nLives: 3'), isNull);
      expect(LogMessageDisplay.callStackLine('Foo:Bar () first'), isNull);
    });
  });

  test('dimming starts at the stack, in the text as shown', () {
    final display = LogMessageDisplay.of(
      debugLog,
      richText: true,
      maxLines: 0,
      dimCallStack: true,
    );
    expect(display.text.startsWith('Player spawned\n'), isTrue);
    expect(display.dimFrom, 'Player spawned\n'.length);

    final cut = LogMessageDisplay.of(
      debugLog,
      richText: true,
      maxLines: 1,
      dimCallStack: true,
    );
    expect(cut.dimFrom, isNull);

    expect(
      LogMessageDisplay.of(debugLog, richText: true, maxLines: 0).dimFrom,
      isNull,
    );
  });

  test('dimmedFrom splits the runs and fades what follows', () {
    const base = TextStyle(color: Color(0xFFFFFFFF));
    const red = TextStyle(color: Color(0xFFFF0000));
    final runs = LogRow.dimmedFrom([(4, red), (10, base)], base, 10, 6)!;
    expect(runs.map((r) => r.$1), [4, 6, 10]);
    expect(runs[0].$2.color, red.color);
    expect(runs[1].$2.color, base.color);
    expect(runs[2].$2.color!.a, closeTo(0.5, 0.01));

    final plain = LogRow.dimmedFrom(null, base, 10, 3)!;
    expect(plain.map((r) => r.$1), [3, 10]);
    expect(LogRow.dimmedFrom(null, base, 10, null), isNull);
  });

  group('bracketsBold', () {
    const base = TextStyle(color: Color(0xFFFFFFFF));
    const red = TextStyle(color: Color(0xFFFF0000));

    test('text in brackets is a step bolder', () {
      const text = '[Ads] loaded in [12 ms]';
      final runs = LogRow.bracketsBold(null, base, text, text.length)!;
      expect(runs.map((r) => r.$1), [5, 16, 23]);
      expect(runs[0].$2.fontWeight, FontWeight.w600);
      expect(runs[1].$2.fontWeight, isNull);
      expect(runs[2].$2.fontWeight, FontWeight.w600);
    });

    test('keeps rich-text colours and skips the call stack', () {
      const text = 'Hi [Net] x\n  at A.B () [0x0]';
      final runs = LogRow.bracketsBold(
        [(5, red), (text.length, base)],
        base,
        text,
        text.indexOf('\n') + 1,
      )!;
      expect(runs.map((r) => r.$1), [3, 5, 8, text.length]);
      expect(runs[1].$2.color, red.color);
      expect(runs[1].$2.fontWeight, FontWeight.w600);
      expect(runs[2].$2.color, base.color);
      expect(runs[2].$2.fontWeight, FontWeight.w600);
      expect(runs[3].$2.fontWeight, isNull);
    });

    test('nothing to do without a closed pair on one line', () {
      expect(LogRow.bracketsBold(null, base, 'a [b', 4), isNull);
      expect(LogRow.bracketsBold(null, base, 'a [b\nc]', 7), isNull);
      expect(LogRow.bracketsBold(null, base, 'a [] b', 6), isNull);
    });
  });

  testWidgets('a Unity line from logcat renders its tags and dims its stack', (
    tester,
  ) async {
    final parser = LogcatParser();
    final lines = [
      '[ 12-14 10:00:00.000  1234: 1260 I/Unity    ]',
      ...debugLog.split('\n'),
      '',
      '[ 12-14 10:00:01.000  1234: 1260 I/Unity    ]',
    ];
    final entries = [for (final l in lines) ...parser.addLine(l)];
    expect(entries.single.tag, 'Unity');

    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: LogViewer(
            logs: entries,
            scrollController: scroll,
            wrapText: false,
            richText: true,
          ),
        ),
      ),
    );
    await tester.pump();

    final spans = <TextSpan>[];
    for (final w in tester.widgetList<RichText>(find.byType(RichText))) {
      w.text.visitChildren((child) {
        if (child is TextSpan && child.text != null) spans.add(child);
        return true;
      });
    }
    final all = spans.map((s) => s.text).join();
    expect(all, contains('Player spawned'));
    expect(all, isNot(contains('<color')));
    final player = spans.firstWhere((s) => s.text == 'Player');
    expect(player.style?.color, const Color(0xFFFFA500));
    final frame = spans.firstWhere(
      (s) => s.text!.contains('UnityEngine.Debug:Log'),
    );
    final message = spans.firstWhere((s) => s.text == ' spawned\n');
    expect(frame.style!.color!.a, lessThan(message.style!.color!.a));
  });
}
