import 'package:flutter/foundation.dart';

import '../data/models/log_entry.dart';
import 'unity_rich_text.dart';

/// A log message as its row shows it: rich-text markup rendered (when the tab
/// asks for it) and cut to the tab's lines per message.
///
/// Only the row's look changes. Filters, search matching, copy and export all
/// keep working on [LogEntry.message] as it was logged.
@immutable
class const LogMessageDisplay({
  /// What the row shows.
  required final String text,

  /// How [text] is styled, `(end, attributes)` runs as [RichTextResult] has
  /// them; null for plain text.
  required final List<(int, RichTextAttributes)>? runs,

  /// Lines of the message the cut left out; 0 when it is shown whole.
  required final int hiddenLineCount,
}) {
  /// [message] shown with [richText] markup rendered and at most [maxLines]
  /// lines (0 or less shows every line).
  static LogMessageDisplay of(
    String message, {
    required bool richText,
    required int maxLines,
  }) {
    final parsed = richText ? UnityRichText.parse(message) : null;
    return _truncate(
      parsed?.text ?? message,
      parsed?.runs,
      maxLines,
    );
  }

  /// [of] for [entry], with the rich-text parse kept on the entry so a row
  /// scrolled back into view doesn't parse its message again.
  static LogMessageDisplay forEntry(
    LogEntry entry, {
    required bool richText,
    required int maxLines,
  }) {
    if (!richText) {
      return _truncate(entry.message, null, maxLines);
    }
    var parsed = _parsed[entry];
    if (parsed == null) {
      parsed = _Parsed(UnityRichText.parse(entry.message));
      _parsed[entry] = parsed;
    }
    final result = parsed.result;
    return _truncate(result?.text ?? entry.message, result?.runs, maxLines);
  }

  static final Expando<_Parsed> _parsed = Expando('richText');

  static LogMessageDisplay _truncate(
    String text,
    List<(int, RichTextAttributes)>? runs,
    int maxLines,
  ) {
    if (maxLines <= 0) {
      return LogMessageDisplay(text: text, runs: runs, hiddenLineCount: 0);
    }
    var cut = -1;
    var from = 0;
    for (var line = 0; line < maxLines; line++) {
      cut = text.indexOf('\n', from);
      if (cut < 0) {
        return LogMessageDisplay(text: text, runs: runs, hiddenLineCount: 0);
      }
      from = cut + 1;
    }
    var hidden = 1;
    for (var i = from; i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) hidden++;
    }
    List<(int, RichTextAttributes)>? clipped;
    if (runs != null) {
      clipped = <(int, RichTextAttributes)>[];
      for (final (end, attributes) in runs) {
        if (end >= cut) {
          clipped.add((cut, attributes));
          break;
        }
        clipped.add((end, attributes));
      }
    }
    return LogMessageDisplay(
      text: text.substring(0, cut),
      runs: clipped,
      hiddenLineCount: hidden,
    );
  }
}

/// A parse result, null included, as an [Expando] can hold it.
class const _Parsed(final RichTextResult? result);
