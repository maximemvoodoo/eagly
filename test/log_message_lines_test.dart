import 'package:eagly/features/logs/presentation/components/log_viewer.dart';
import 'package:eagly/presentation/theme/app_theme.dart';
import 'package:eagly/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/session_test_support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  Future<void> pump(
    WidgetTester tester, {
    required String message,
    int messageMaxLines = 0,
    bool richText = false,
  }) async {
    // Wide enough for the fixed columns and the message's chip after them.
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: LogViewer(
            logs: [testLogEntry(message: message)],
            scrollController: scrollController,
            wrapText: false,
            messageMaxLines: messageMaxLines,
            richText: richText,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  bool shows(String text) =>
      find.textContaining(text, findRichText: true).evaluate().isNotEmpty;

  testWidgets('a long message shows its first lines and unfolds from a chip', (
    tester,
  ) async {
    await pump(
      tester,
      message: 'NullReferenceException\nat Foo.Bar()\nat Baz.Qux()',
      messageMaxLines: 1,
    );
    final chip = find.byKey(const ValueKey('log-message-lines-chip'));
    expect(chip, findsOneWidget);
    expect(find.text('+2 lines'), findsOneWidget);
    expect(shows('at Foo.Bar()'), isFalse);

    await tester.tap(chip);
    await tester.pump();
    expect(shows('at Baz.Qux()'), isTrue);
    expect(find.text('Show less'), findsOneWidget);

    await tester.tap(chip);
    await tester.pump();
    expect(shows('at Foo.Bar()'), isFalse);
  });

  testWidgets('no chip when the message fits or there is no limit', (
    tester,
  ) async {
    await pump(tester, message: 'one\ntwo', messageMaxLines: 2);
    expect(find.byKey(const ValueKey('log-message-lines-chip')), findsNothing);

    await pump(tester, message: 'one\ntwo\nthree');
    expect(find.byKey(const ValueKey('log-message-lines-chip')), findsNothing);
  });

  testWidgets('rich text renders Unity tags instead of showing them', (
    tester,
  ) async {
    await pump(tester, message: 'Player <b>spawned</b>', richText: true);
    expect(shows('Player spawned'), isTrue);
    expect(shows('<b>'), isFalse);

    final bold = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((w) => w.text)
        .expand((span) {
          final spans = <TextSpan>[];
          span.visitChildren((child) {
            if (child is TextSpan && child.text == 'spawned') spans.add(child);
            return true;
          });
          return spans;
        });
    expect(bold.single.style?.fontWeight, FontWeight.w700);

    await pump(tester, message: 'Player <b>spawned</b>');
    expect(shows('Player <b>spawned</b>'), isTrue);
  });
}
