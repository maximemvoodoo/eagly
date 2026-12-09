import 'dart:ui' show Color;

import 'package:eagly/features/logs/services/log_message_display.dart';
import 'package:eagly/features/logs/services/unity_rich_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UnityRichText.parse', () {
    test('plain text and stray markup are left alone', () {
      expect(UnityRichText.parse('no tags here'), isNull);
      expect(UnityRichText.parse('a < b && c > d'), isNull);
      expect(UnityRichText.parse('<b>never closed'), isNull);
      expect(UnityRichText.parse('stray </b> close'), isNull);
      expect(UnityRichText.parse('<div>html</div>'), isNull);
      expect(UnityRichText.parse('<color=notacolour>x</color>'), isNull);
    });

    test('takes out paired tags and styles what they hold', () {
      final result = UnityRichText.parse('a <b>bold</b> c')!;
      expect(result.text, 'a bold c');
      expect(result.runs, [
        (2, RichTextAttributes.plain),
        (6, const RichTextAttributes(bold: true)),
        (8, RichTextAttributes.plain),
      ]);
    });

    test('nests, innermost colour and size win', () {
      final result = UnityRichText.parse(
        '<color=red><b>x<color=#00ff00><size=20>y</size></color></b>z</color>',
      )!;
      expect(result.text, 'xyz');
      const red = Color(0xFFFF0000);
      expect(result.runs, [
        (1, const RichTextAttributes(bold: true, color: red)),
        (
          2,
          const RichTextAttributes(
            bold: true,
            color: Color(0xFF00FF00),
            size: 20,
          ),
        ),
        (3, const RichTextAttributes(color: red)),
      ]);
    });

    test('an unpaired tag stays in the text beside paired ones', () {
      final result = UnityRichText.parse('<b>bold</b> and <i>open')!;
      expect(result.text, 'bold and <i>open');
      expect(result.runs.last.$1, result.text.length);
    });

    test('crossed tags keep only the pair that closes in order', () {
      final result = UnityRichText.parse('<b><i>x</b></i>')!;
      expect(result.text, '<b>x</b>');
      expect(result.runs, [
        (3, RichTextAttributes.plain),
        (8, const RichTextAttributes(italic: true)),
      ]);
    });

    test('colours: names, short and long hex, alpha, quotes', () {
      expect(UnityRichText.parseColor('orange'), const Color(0xFFFFA500));
      expect(UnityRichText.parseColor('#f80'), const Color(0xFFFF8800));
      expect(UnityRichText.parseColor('#ff880080'), const Color(0x80FF8800));
      expect(UnityRichText.parseColor('#12345'), isNull);
      final quoted = UnityRichText.parse('<color="#ff0000">x</color>')!;
      expect(quoted.runs.single.$2.color, const Color(0xFFFF0000));
    });
  });

  group('LogMessageDisplay', () {
    test('shows every line when unlimited', () {
      final display = LogMessageDisplay.of(
        'a\nb\nc',
        richText: false,
        maxLines: 0,
      );
      expect(display.text, 'a\nb\nc');
      expect(display.hiddenLineCount, 0);
    });

    test('cuts to the first lines and counts the rest', () {
      final display = LogMessageDisplay.of(
        'a\nb\nc\nd',
        richText: false,
        maxLines: 2,
      );
      expect(display.text, 'a\nb');
      expect(display.hiddenLineCount, 2);
      expect(
        LogMessageDisplay.of(
          'a\nb',
          richText: false,
          maxLines: 2,
        ).hiddenLineCount,
        0,
      );
    });

    test('cuts after the markup is rendered and clips its runs', () {
      final display = LogMessageDisplay.of(
        '<b>first\nsecond</b>\nthird',
        richText: true,
        maxLines: 1,
      );
      expect(display.text, 'first');
      expect(display.runs, [(5, const RichTextAttributes(bold: true))]);
      expect(display.hiddenLineCount, 2);
    });

    test('rich text off shows the tags as written', () {
      final display = LogMessageDisplay.of(
        '<b>x</b>',
        richText: false,
        maxLines: 0,
      );
      expect(display.text, '<b>x</b>');
      expect(display.runs, isNull);
    });
  });
}
