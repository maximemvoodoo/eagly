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

  /// Where a Unity call stack starts in [text], drawn dimmed from there to
  /// the end; null when there is none to dim (or it was cut off).
  final int? dimFrom,
}) {
  /// [message] shown with [richText] markup rendered and at most [maxLines]
  /// lines (0 or less shows every line).
  ///
  /// With [dimCallStack], a call stack after the first line (see
  /// [callStackLine]) is marked to be drawn dimmed.
  static LogMessageDisplay of(
    String message, {
    required bool richText,
    required int maxLines,
    bool dimCallStack = false,
  }) {
    final parsed = richText ? UnityRichText.parse(message) : null;
    return _truncate(
      parsed?.text ?? message,
      parsed?.runs,
      maxLines,
      dimCallStack ? callStackLine(message) : null,
    );
  }

  /// [of] for [entry], with the rich-text parse kept on the entry so a row
  /// scrolled back into view doesn't parse its message again.
  static LogMessageDisplay forEntry(
    LogEntry entry, {
    required bool richText,
    required int maxLines,
    bool dimCallStack = false,
  }) {
    int? stackLine;
    if (dimCallStack) {
      stackLine = _stackLines[entry];
      if (stackLine == null) {
        stackLine = callStackLine(entry.message) ?? -1;
        _stackLines[entry] = stackLine;
      }
      if (stackLine < 0) stackLine = null;
    }
    if (!richText) {
      return _truncate(entry.message, null, maxLines, stackLine);
    }
    var parsed = _parsed[entry];
    if (parsed == null) {
      parsed = _Parsed(UnityRichText.parse(entry.message));
      _parsed[entry] = parsed;
    }
    final result = parsed.result;
    return _truncate(
      result?.text ?? entry.message,
      result?.runs,
      maxLines,
      stackLine,
    );
  }

  static final Expando<_Parsed> _parsed = Expando('richText');
  static final Expando<int> _stackLines = Expando('callStackLine');

  /// The index of the line where [message]'s call stack starts, or null when
  /// it has none. Only a line after the first counts, so a message is never
  /// dimmed whole. Recognised frames, as Unity writes them:
  ///
  /// - `UnityEngine.Debug:Log (object)` / `Player:Start () (at Assets/P.cs:12)`
  ///   — `Type:Method (`, with or without the space;
  /// - `  at Player.Start () [0x00000] in <…>:0` — an exception's frames;
  /// - `(Filename: ./Runtime/Export/Debug/Debug.bindings.h Line: 35)` — the
  ///   footer Unity adds on Android, even with stack traces off.
  static int? callStackLine(String message) {
    var start = message.indexOf('\n');
    var line = 1;
    while (start >= 0) {
      final from = start + 1;
      final next = message.indexOf('\n', from);
      final text = message.substring(from, next < 0 ? message.length : next);
      if (_stackFrame.hasMatch(text)) return line;
      start = next;
      line++;
    }
    return null;
  }

  static final RegExp _stackFrame = RegExp(
    r'^\s*(?:at\s+\S.*\(|\(Filename: |[\w.`<>\[\],+$/]+:[\w.`<>\[\],+$]+\s?\()',
  );

  static LogMessageDisplay _truncate(
    String text,
    List<(int, RichTextAttributes)>? runs,
    int maxLines,
    int? stackLine,
  ) {
    final dimFrom = stackLine == null ? null : _lineOffset(text, stackLine);
    if (maxLines <= 0) {
      return LogMessageDisplay(
        text: text,
        runs: runs,
        hiddenLineCount: 0,
        dimFrom: dimFrom,
      );
    }
    var cut = -1;
    var from = 0;
    for (var line = 0; line < maxLines; line++) {
      cut = text.indexOf('\n', from);
      if (cut < 0) {
        return LogMessageDisplay(
          text: text,
          runs: runs,
          hiddenLineCount: 0,
          dimFrom: dimFrom,
        );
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
      dimFrom: dimFrom != null && dimFrom < cut ? dimFrom : null,
    );
  }

  /// Where line [line] (0-based) of [text] starts; null past its end.
  static int? _lineOffset(String text, int line) {
    var offset = 0;
    for (var i = 0; i < line; i++) {
      final next = text.indexOf('\n', offset);
      if (next < 0) return null;
      offset = next + 1;
    }
    return offset;
  }
}

/// A parse result, null included, as an [Expando] can hold it.
class const _Parsed(final RichTextResult? result);
