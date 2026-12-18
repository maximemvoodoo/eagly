import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../data/models/log_column.dart';
import '../../data/models/log_entry.dart';
import '../../data/models/log_message_color.dart';
import '../../services/log_display_list.dart';
import '../../services/log_message_display.dart';
import '../../services/unity_rich_text.dart';
import '../../../../presentation/components/hover_builder.dart';
import '../../../../presentation/theme/app_theme.dart';
import '../../../../utils/log_entry_utils.dart';
import '../../../../utils/log_timestamp.dart';
import '../../../../utils/text_search_pattern.dart';
import '../log_viewer_constants.dart';
import 'log_viewer.dart';

class const LogRow({
  super.key,
  required final LogEntry log,
  required final int index,
  required final double messageWidth,
  required final bool isSelected,
  required final double Function(LogColumn) widthOf,
  required final bool Function(LogColumn) isVisible,
  required final LogColumn? lastVisibleColumn,
  required final TextSearchConfig search,
  required final int? currentMatchLogIndex,
  required final bool wrapText,
  required final TextStyle monoStyle,
  required final bool wholeRowSelectionEnabled,
  required final bool allowSelectionStart,
  final VoidCallback? onRowSelectionChanged,
  final ValueChanged<PointerDownEvent>? onSelectionPointerDown,
  final ValueChanged<PointerMoveEvent>? onSelectionPointerMove,
  final ValueChanged<Offset>? onRowContextMenuRequested,
  required final String Function(LogColumn) contentValueForColumn,

  /// How wide a special entry's divider runs: the viewport, so its centred
  /// label is on screen however wide the scrollable content is. Null fills
  /// whatever width the row is given.
  final double? specialRowWidth,

  /// The run of repeats this row heads, which puts a count chip at the end
  /// of its message; null for a single line.
  final LogRepeat? repeat,

  /// Unfolds or folds [repeat], from its chip.
  final VoidCallback? onToggleRepeat,

  /// The message as this row shows it — rich text rendered, cut to the
  /// tab's lines per message. Null shows [log]'s message as it is.
  final LogMessageDisplay? messageDisplay,

  /// Whether the message was unfolded past the tab's lines per message.
  final bool messageExpanded = false,

  /// Unfolds or folds a message cut to the tab's lines per message, from
  /// its chip; null leaves the chip out.
  final VoidCallback? onToggleMessageExpanded,

  /// The colour the message is drawn in (Settings → Message colour).
  final LogMessageColor messageColor = LogMessageColor.neutral,

  /// Whether to draw dimmed lines under the row and between its columns
  /// (Settings → Gridlines).
  final bool showGridlines = false,
}) extends StatelessWidget {
  Color _specialAccentColor(BuildContext context) {
    final theme = context.eaglyTheme;
    return switch (log.type) {
      LogEntryType.started || LogEntryType.resumed => theme.statusLiveColor,
      LogEntryType.paused => theme.statusPausedColor,
      LogEntryType.stopped => theme.statusStoppedColor,
      LogEntryType.error => theme.errorColor,
      LogEntryType.notice => theme.inlineNoticeForeground,
      LogEntryType.restarted || LogEntryType.log => theme.infoColor,
    };
  }

  IconData _specialIcon() {
    return switch (log.type) {
      LogEntryType.started => Icons.play_arrow_rounded,
      LogEntryType.resumed => Icons.play_circle_outline_rounded,
      LogEntryType.paused => Icons.pause_circle_outline_rounded,
      LogEntryType.stopped => Icons.stop_circle_outlined,
      LogEntryType.error => Icons.error_outline_rounded,
      LogEntryType.notice => Icons.info_outline_rounded,
      LogEntryType.restarted => Icons.refresh_rounded,
      LogEntryType.log => Icons.article_outlined,
    };
  }

  /// What a divider says in its accent, and the rest after it. A restart
  /// leads with the app it is about — "com.example.notes" · "restarted · pid
  /// 4121 → 4188" — rather than its type, which the message already says.
  (String, String) _specialLabelAndMessage() {
    final message = log.message.trim();
    final package = log.packageName?.trim() ?? '';
    if (log.type == LogEntryType.restarted &&
        package.isNotEmpty &&
        message.startsWith('$package ')) {
      return (package, message.substring(package.length + 1));
    }
    return (log.typeLabel, message);
  }

  /// `HH:mm:ss` of a special entry; the date and milliseconds say nothing a
  /// divider between runs needs. Shown as it is when it doesn't parse.
  String _specialTimeText() {
    final timestamp = log.timestamp.trim();
    return LogTimestampParts.tryParse(timestamp)?.time ?? timestamp;
  }

  /// Text that takes no space and draws nothing, yet is part of what a
  /// selection copies.
  static const _hiddenTextStyle = TextStyle(
    fontSize: 0,
    height: 0,
    color: Colors.transparent,
  );

  TextSpan _selectionSeparatorSpan(String text) {
    return TextSpan(text: text, style: _hiddenTextStyle);
  }

  TextSpan _cellSeparatorSpan() {
    return _selectionSeparatorSpan(' ');
  }

  TextSpan _rowTerminatorSpan() {
    return _selectionSeparatorSpan('\n ');
  }

  /// [text] as selectable spans, search matches highlighted. [styleRuns]
  /// styles it in pieces — each `(end, style)` covers the text up to `end`,
  /// the last ending at `text.length` — and a match spanning two pieces is
  /// highlighted in both.
  Widget _buildSelectableText(
    BuildContext context,
    String text,
    TextStyle style, {
    List<(int, TextStyle)>? styleRuns,
    Color? highlightColor,
    TextOverflow? overflow,
    bool softWrap = false,
    bool appendCellSeparator = false,
    bool appendRowTerminator = false,
    List<InlineSpan> trailing = const [],
  }) {
    final children = <InlineSpan>[];
    final pattern = TextSearchPattern.fromConfig(search);
    final matches =
        !pattern.isActive || highlightColor == null || !pattern.isValid
        ? const <TextSearchMatch>[]
        : pattern.allMatches(text);
    final runs = styleRuns ?? [(text.length, style)];

    // Cut wherever a style run or a match starts or ends; each piece takes
    // its run's style, highlighted when it lies inside a match.
    final cuts = <int>{
      0,
      text.length,
      for (final (end, _) in runs) end,
      for (final match in matches) ...[match.start, match.end],
    }.toList()..sort();
    var runIndex = 0;
    var matchIndex = 0;
    for (var i = 0; i + 1 < cuts.length; i++) {
      final start = cuts[i];
      final end = cuts[i + 1];
      while (runIndex < runs.length - 1 && runs[runIndex].$1 <= start) {
        runIndex++;
      }
      while (matchIndex < matches.length && matches[matchIndex].end <= start) {
        matchIndex++;
      }
      final runStyle = runs[runIndex].$2;
      final inMatch =
          matchIndex < matches.length && matches[matchIndex].start <= start;
      children.add(
        TextSpan(
          text: text.substring(start, end),
          style: inMatch
              ? runStyle.copyWith(
                  backgroundColor: highlightColor,
                  color: context.eaglyTheme.searchHighlightForeground,
                )
              : runStyle,
        ),
      );
    }
    // An empty text is still one span.
    if (children.isEmpty) children.add(TextSpan(text: '', style: style));
    children.addAll(trailing);
    if (appendCellSeparator) {
      children.add(_cellSeparatorSpan());
    }
    if (appendRowTerminator) {
      children.add(_rowTerminatorSpan());
    }

    return Text.rich(
      TextSpan(style: style, children: children),
      style: style,
      overflow: overflow,
      softWrap: softWrap,
    );
  }

  /// The timestamp as its time of day, the milliseconds a step dimmer; the
  /// date moves to the column header. The date is still in the text — drawn
  /// at zero size, like the cell separators — so a selection copies the
  /// timestamp whole. One that doesn't parse is shown as it is.
  Widget _timestampCell(
    BuildContext context,
    String timestamp,
    TextStyle style, {
    Color? highlightColor,
    bool appendCellSeparator = false,
    bool appendRowTerminator = false,
  }) {
    final parts = LogTimestampParts.tryParse(timestamp);
    final dateEnd = parts?.datePrefix.length ?? 0;
    final timeEnd = dateEnd + (parts?.time.length ?? 0);
    return SizedBox(
      width: widthOf(LogColumn.timestamp),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: _buildSelectableText(
          context,
          timestamp,
          style,
          styleRuns: parts == null
              ? null
              : [
                  (dateEnd, style.merge(_hiddenTextStyle)),
                  (timeEnd, style),
                  (
                    timestamp.length,
                    style.copyWith(
                      color: context.eaglyTheme.timestampFractionColor,
                    ),
                  ),
                ],
          highlightColor: highlightColor,
          appendCellSeparator: appendCellSeparator,
          appendRowTerminator: appendRowTerminator,
        ),
      ),
    );
  }

  Widget _levelCell(
    BuildContext context,
    String level,
    Color levelColor, {
    bool appendCellSeparator = false,
    bool appendRowTerminator = false,
  }) {
    // A soft tint with the letter in the level colour: a solid block on
    // every row made the column the loudest thing on screen.
    return SizedBox(
      width: widthOf(LogColumn.level),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Container(
          key: const ValueKey('log-level-badge'),
          decoration: BoxDecoration(
            color: context.eaglyTheme.logBadgeFill(levelColor),
            borderRadius: BorderRadius.circular(3),
          ),
          alignment: Alignment.center,
          child: _buildSelectableText(
            context,
            level,
            monoStyle.copyWith(color: levelColor, fontWeight: FontWeight.w700),
            appendCellSeparator: appendCellSeparator,
            appendRowTerminator: appendRowTerminator,
          ),
        ),
      ),
    );
  }

  Widget _fixedCell(
    BuildContext context,
    String text,
    double width,
    TextStyle style, {
    Color? highlightColor,
    bool appendCellSeparator = false,
    bool appendRowTerminator = false,
  }) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: _buildSelectableText(
          context,
          text,
          style,
          highlightColor: highlightColor,
          appendCellSeparator: appendCellSeparator,
          appendRowTerminator: appendRowTerminator,
        ),
      ),
    );
  }

  Widget _selectionCell(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final child = SizedBox(
      width: kSelectionColumnWidth,
      child: Center(
        child: Icon(
          isSelected ? Icons.check_box : Icons.check_box_outline_blank,
          size: 18,
          color: isSelected
              ? colorScheme.primary.withValues(alpha: 0.9)
              : colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
        ),
      ),
    );
    if (wholeRowSelectionEnabled) {
      return child;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Listener(
        key: ValueKey('row-selection-detector-$index'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: onSelectionPointerDown,
        onPointerMove: onSelectionPointerMove,
        child: child,
      ),
    );
  }

  // Approximates the row height from font metrics to size hit-test areas without
  // IntrinsicHeight (which would add an extra measure pass per row).
  double _approximateRowHeight() => estimateHeight(
    message: messageDisplay?.text ?? log.message,
    monoStyle: monoStyle,
    wrapText: wrapText,
    messageWidth: messageWidth,
  );

  /// A row's height from font metrics alone, without laying it out: one line
  /// of [monoStyle], or — with [wrapText] — as many as [message] wraps to in
  /// [messageWidth]. [textScaler] is the app zoom, when the caller needs the
  /// height as rendered.
  static double estimateHeight({
    required String message,
    required TextStyle monoStyle,
    required bool wrapText,
    required double messageWidth,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final fontSize = textScaler.scale(monoStyle.fontSize ?? 12);
    final lineHeight = monoStyle.height ?? 1.2;
    const verticalPadding = 4.0; // Padding(vertical: 2) → 2 top + 2 bottom
    if (!wrapText || messageWidth <= 0) {
      return fontSize * lineHeight + verticalPadding;
    }
    // Monospace char width ≈ 0.6× font size; estimate how many lines message wraps to.
    final charsPerLine = (messageWidth / (fontSize * 0.6)).clamp(
      1.0,
      double.infinity,
    );
    final lines = (message.length / charsPerLine).ceil().clamp(1, 200);
    return fontSize * lineHeight * lines + verticalPadding;
  }

  Widget _selectionDetector(int detectorIndex) {
    final enabled = allowSelectionStart && onSelectionPointerDown != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      child: Listener(
        key: ValueKey('row-selection-detector-$index-$detectorIndex'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: enabled ? onSelectionPointerDown : null,
        onPointerMove: onSelectionPointerMove,
        child: ColoredBox(
          color: Colors.transparent,
          child: SizedBox(
            width: LogViewer.columnSpacing,
            height: _approximateRowHeight(),
          ),
        ),
      ),
    );
  }

  Widget _columnGap(int detectorIndex) {
    if (wholeRowSelectionEnabled) {
      return const SizedBox(width: LogViewer.columnSpacing);
    }
    return _selectionDetector(detectorIndex);
  }

  /// A session marker ("Started", "Paused", …) as a divider between runs: a
  /// hairline across the row, broken by the label in the middle. A boxed
  /// tile read as a log line of its own; a rule reads as a seam.
  Widget _buildSpecialRow(
    BuildContext context, {
    Color? highlightColor,
    required bool isCurrentMatch,
  }) {
    final theme = context.eaglyTheme;
    final accentColor = _specialAccentColor(context);
    final lineColor = Theme.of(context).colorScheme.outlineVariant;
    final timeStyle = monoStyle.copyWith(
      color: theme.tertiaryTextColor,
      fontSize: (monoStyle.fontSize ?? 12) - 1,
    );
    final messageStyle = monoStyle.copyWith(color: theme.secondaryTextColor);
    final timeText = _specialTimeText();
    final (labelText, messageText) = _specialLabelAndMessage();

    Widget line() => Expanded(child: Container(height: 1, color: lineColor));

    // Sized so the row never overflows, however narrow the pane: the type
    // label takes at most a third, the message the rest, and the time only
    // shows once there is room for it beside them.
    Widget label(double maxWidth) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_specialIcon(), size: 13, color: accentColor),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth / 3),
            child: _buildSelectableText(
              context,
              labelText,
              monoStyle.copyWith(
                color: accentColor,
                fontWeight: FontWeight.w600,
              ),
              highlightColor: highlightColor,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (messageText.isNotEmpty) ...[
            const SizedBox(width: 8),
            Flexible(
              child: _buildSelectableText(
                context,
                messageText,
                messageStyle,
                highlightColor: highlightColor,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          if (timeText.isNotEmpty && maxWidth >= _specialRowTimeMinWidth) ...[
            const SizedBox(width: 8),
            _buildSelectableText(
              context,
              timeText,
              timeStyle,
              highlightColor: highlightColor,
            ),
          ],
        ],
      );
    }

    return SelectionContainer.disabled(
      child: Container(
        color: isCurrentMatch ? theme.searchCurrentRowColor : null,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Align(
          alignment: Alignment.centerLeft,
          // Across what the pane shows, not the whole scrollable width: with
          // wrapping off the content can be thousands of pixels wide, and a
          // label centred in that would start off screen.
          child: SizedBox(
            key: const ValueKey('special-log-row'),
            width: specialRowWidth == null
                ? null
                : math.max(0, specialRowWidth! - 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Each side keeps a stub of line, so even a label cut short
                // by a narrow pane still reads as a divider.
                const stub = _specialRowLineStub + _specialRowLabelGap;
                final labelMaxWidth = constraints.hasBoundedWidth
                    ? math.max(0.0, constraints.maxWidth - 2 * stub)
                    : double.infinity;
                if (labelMaxWidth < _specialRowLabelMinWidth) {
                  return Container(height: 1, color: lineColor);
                }
                return Row(
                  children: [
                    line(),
                    const SizedBox(width: _specialRowLabelGap),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: labelMaxWidth),
                      child: label(labelMaxWidth),
                    ),
                    const SizedBox(width: _specialRowLabelGap),
                    line(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// The text of the chip that unfolds a message cut short by [hiddenLines]
  /// lines — "+12 lines" — or folds it back once [expanded]; null when the
  /// message has no chip. For measuring the message column; see
  /// [_MessageLinesChip].
  static String? linesChipText(int hiddenLines, {required bool expanded}) {
    if (expanded) return 'Show less';
    if (hiddenLines <= 0) return null;
    return hiddenLines == 1 ? '+1 line' : '+$hiddenLines lines';
  }

  /// [rowStyle] with a rich-text run's [attributes] on top. A `<size>` is in
  /// the Unity console's pixels, where 12 is a normal line; it scales with
  /// the log font and stays between half and three times its size.
  static TextStyle richTextStyle(
    TextStyle rowStyle,
    RichTextAttributes attributes,
  ) {
    if (attributes.isPlain) return rowStyle;
    final baseSize = rowStyle.fontSize ?? 12;
    final size = attributes.size;
    return rowStyle.copyWith(
      fontWeight: attributes.bold ? FontWeight.w700 : null,
      fontStyle: attributes.italic ? FontStyle.italic : null,
      color: attributes.color,
      fontSize: size == null
          ? null
          : (size * baseSize / 12).clamp(baseSize / 2, baseSize * 3),
    );
  }

  /// [runs] (or [rowStyle] over the whole [length] when null) with
  /// everything from [from] on dimmed — a Unity call stack after its
  /// message. Each piece keeps its own colour, faded.
  static List<(int, TextStyle)>? dimmedFrom(
    List<(int, TextStyle)>? runs,
    TextStyle rowStyle,
    int length,
    int? from,
  ) {
    if (from == null || from >= length) return runs;
    final source = runs ?? [(length, rowStyle)];
    final result = <(int, TextStyle)>[];
    var start = 0;
    for (final (end, style) in source) {
      if (end <= from) {
        result.add((end, style));
      } else {
        if (start < from) result.add((from, style));
        result.add((end, dimmed(style, rowStyle)));
      }
      start = end;
    }
    return result;
  }

  /// [runs] (or [rowStyle] over the whole [text] when null) with every
  /// `[…]` before [limit] — `[Ads]`, `[Network] 200 OK` — a step bolder, so
  /// the labels apps put in their messages stand out. A bracket pair counts
  /// on one line and up to 80 characters; a call stack (from [limit]) is
  /// left alone.
  static List<(int, TextStyle)>? bracketsBold(
    List<(int, TextStyle)>? runs,
    TextStyle rowStyle,
    String text,
    int limit,
  ) {
    if (!text.contains('[')) return runs;
    final ranges = [
      for (final m in _bracketed.allMatches(text))
        if (m.end <= limit) (m.start, m.end),
    ];
    if (ranges.isEmpty) return runs;
    final source = runs ?? [(text.length, rowStyle)];
    final cuts = <int>{
      for (final (end, _) in source) end,
      for (final (start, end) in ranges) ...[start, end],
    }.where((c) => c > 0 && c <= text.length).toList()..sort();
    final result = <(int, TextStyle)>[];
    var runIndex = 0;
    var rangeIndex = 0;
    var start = 0;
    for (final end in cuts) {
      while (source[runIndex].$1 < end) {
        runIndex++;
      }
      while (rangeIndex < ranges.length && ranges[rangeIndex].$2 <= start) {
        rangeIndex++;
      }
      final style = source[runIndex].$2;
      final inside =
          rangeIndex < ranges.length && ranges[rangeIndex].$1 <= start;
      result.add((end, inside ? _bolder(style) : style));
      start = end;
    }
    return result;
  }

  static final RegExp _bracketed = RegExp(r'\[[^\[\]\n]{1,80}\]');

  static TextStyle _bolder(TextStyle style) {
    final weight = style.fontWeight ?? FontWeight.w400;
    return weight.value >= FontWeight.w600.value
        ? style
        : style.copyWith(fontWeight: FontWeight.w600);
  }

  /// [style] faded for a call stack.
  static TextStyle dimmed(TextStyle style, TextStyle rowStyle) {
    final color = style.color ?? rowStyle.color;
    if (color == null) return style;
    return style.copyWith(color: color.withValues(alpha: color.a * 0.5));
  }

  /// The chip's text for [repeat] — "×248 over 2.1 s" — for measuring the
  /// message column; see [_RepeatChip].
  static String repeatChipText(LogRepeat repeat) {
    final span = formatRepeatSpan(repeat.span);
    return span == null ? '×${repeat.count}' : '×${repeat.count} over $span';
  }

  static const double _specialRowLineStub = 12;
  static const double _specialRowLabelGap = 8;
  static const double _specialRowLabelMinWidth = 40;
  static const double _specialRowTimeMinWidth = 200;

  /// The level's color is carried by the badge and the message; repeating it
  /// on every cell made a row one solid stripe. The other cells step down:
  /// who logged it (package, tag) at secondary, when and which thread at
  /// tertiary — still there to scan, but the message reads first.
  TextStyle _cellStyle(EaglyTheme theme, LogColumn column, TextStyle message) {
    return switch (column) {
      LogColumn.pid ||
      LogColumn.tag => monoStyle.copyWith(color: theme.secondaryTextColor),
      LogColumn.timestamp ||
      LogColumn.tid => monoStyle.copyWith(color: theme.tertiaryTextColor),
      LogColumn.level || LogColumn.message => message,
    };
  }

  Widget _messageCell(
    BuildContext context,
    TextStyle rowStyle,
    Color levelColor,
    Color? highlightColor,
  ) {
    final display = messageDisplay;
    final text = display?.text ?? log.message;
    final runs = display?.runs;
    final chipText = onToggleMessageExpanded == null
        ? null
        : linesChipText(
            display?.hiddenLineCount ?? 0,
            expanded: messageExpanded,
          );
    return SizedBox(
      width: messageWidth,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: _buildSelectableText(
          context,
          text,
          rowStyle,
          styleRuns: dimmedFrom(
            bracketsBold(
              runs == null
                  ? null
                  : [
                      for (final (end, attributes) in runs)
                        (end, richTextStyle(rowStyle, attributes)),
                    ],
              rowStyle,
              text,
              display?.dimFrom ?? text.length,
            ),
            rowStyle,
            text.length,
            display?.dimFrom,
          ),
          highlightColor: highlightColor,
          softWrap: wrapText,
          appendRowTerminator: lastVisibleColumn == LogColumn.message,
          trailing: [
            if (chipText != null)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _MessageLinesChip(
                    text: chipText,
                    expanded: messageExpanded,
                    levelColor: levelColor,
                    monoStyle: monoStyle,
                    onPressed: onToggleMessageExpanded!,
                  ),
                ),
              ),
            if (repeat != null)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _RepeatChip(
                    repeat: repeat!,
                    levelColor: levelColor,
                    monoStyle: monoStyle,
                    onPressed: onToggleRepeat,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final logTheme = context.eaglyTheme;
    final levelColor = logTheme.logLevelColor(log.level);
    final rowStyle = monoStyle.copyWith(color: levelColor);
    final visible = LogColumn.values
        .where((c) => !c.isExpandable && isVisible(c))
        .toList();

    final isCurrentMatch = currentMatchLogIndex == index;
    final selectedRowColor = Theme.of(context).colorScheme.primary
        .withValues(alpha: 0.10);

    final Color? highlightColor = search.query.isEmpty
        ? null
        : (isCurrentMatch
              ? logTheme.searchCurrentMatchColor
              : logTheme.searchMatchColor);

    if (log.isSpecialEntry) {
      return _buildSpecialRow(
        context,
        highlightColor: highlightColor,
        isCurrentMatch: isCurrentMatch,
      );
    }

    final rowCells = <Widget>[
      _selectionCell(context),
      for (final col in visible)
        if (col == LogColumn.level)
          _levelCell(
            context,
            log.level,
            levelColor,
            appendCellSeparator: lastVisibleColumn != col,
            appendRowTerminator: lastVisibleColumn == col,
          )
        else if (col == LogColumn.timestamp)
          _timestampCell(
            context,
            contentValueForColumn(col),
            _cellStyle(logTheme, col, rowStyle),
            highlightColor: highlightColor,
            appendCellSeparator: lastVisibleColumn != col,
            appendRowTerminator: lastVisibleColumn == col,
          )
        else
          _fixedCell(
            context,
            contentValueForColumn(col),
            widthOf(col),
            _cellStyle(logTheme, col, rowStyle),
            highlightColor: highlightColor,
            appendCellSeparator: lastVisibleColumn != col,
            appendRowTerminator: lastVisibleColumn == col,
          ),
      if (isVisible(LogColumn.message))
        _messageCell(
          context,
          monoStyle.copyWith(
            color: messageColor.resolve(
              logTheme,
              Theme.of(context).brightness,
              log.level,
            ),
          ),
          levelColor,
          highlightColor,
        ),
    ];

    // Where each column gap's centre falls, for the gridlines: the cells'
    // widths in the order they are laid out, a column gap after each.
    final cellWidths = <double>[
      kSelectionColumnWidth,
      for (final col in visible) widthOf(col),
      if (isVisible(LogColumn.message)) messageWidth,
    ];
    final columnLines = <double>[];
    var x = 0.0;
    for (var i = 0; i + 1 < cellWidths.length; i++) {
      x += cellWidths[i];
      columnLines.add(x + LogViewer.columnSpacing / 2);
      x += LogViewer.columnSpacing;
    }

    final rowChildren = <Widget>[];
    for (var cellIndex = 0; cellIndex < rowCells.length; cellIndex++) {
      if (cellIndex > 0) {
        if (cellIndex == 1) {
          // Add an extra gap after the selection cell for better separation.
          rowChildren.add(const SizedBox(width: LogViewer.columnSpacing));
        } else {
          rowChildren.add(_columnGap(cellIndex - 1));
        }
      }
      rowChildren.add(rowCells[cellIndex]);
    }

    final rowContent = Container(
      color: isCurrentMatch
          ? logTheme.searchCurrentRowColor
          : (isSelected ? selectedRowColor : null),
      child: CustomPaint(
        foregroundPainter: showGridlines
            ? _GridlinePainter(
                columnLines: columnLines,
                color: gridlineColor(Theme.of(context)),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rowChildren,
        ),
      ),
    );

    if (!wholeRowSelectionEnabled) {
      return rowContent;
    }

    final selectionEnabled =
        allowSelectionStart && onSelectionPointerDown != null;
    return MouseRegion(
      cursor: selectionEnabled ? SystemMouseCursors.click : MouseCursor.defer,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: selectionEnabled ? onSelectionPointerDown : null,
        onPointerMove: selectionEnabled ? onSelectionPointerMove : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onSecondaryTapDown: onRowContextMenuRequested == null
              ? null
              : (details) => onRowContextMenuRequested!(details.globalPosition),
          child: rowContent,
        ),
      ),
    );
  }
}

// ── Repeat chip ──

/// How long a run of repeats lasted, as its chip says it: "340 ms", "2.1 s",
/// "4 min 12 s", "1 h 5 min". Null for no span or none at all, where "over"
/// would say nothing.
@visibleForTesting
String? formatRepeatSpan(Duration? span) {
  if (span == null || span <= Duration.zero) return null;
  final ms = span.inMilliseconds;
  if (ms < 1000) return '$ms ms';
  if (ms < 60000) return '${(ms / 1000).toStringAsFixed(1)} s';
  if (span.inMinutes < 60) {
    final seconds = span.inSeconds % 60;
    return seconds == 0
        ? '${span.inMinutes} min'
        : '${span.inMinutes} min $seconds s';
  }
  final minutes = span.inMinutes % 60;
  return minutes == 0 ? '${span.inHours} h' : '${span.inHours} h $minutes min';
}

/// The count at the end of a folded run's message: "×248", and how long the
/// run lasted at the tertiary tier, tinted with the row's level colour like
/// its badge. A click unfolds the run in place; on an unfolded run's first
/// row it folds it back.
class const _RepeatChip({
  required final LogRepeat repeat,
  required final Color levelColor,
  required final TextStyle monoStyle,
  required final VoidCallback? onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = context.eaglyTheme;
    final fontSize = (monoStyle.fontSize ?? 12) - 1;
    final span = formatRepeatSpan(repeat.span);
    final tooltip = repeat.expanded
        ? 'Fold these ${repeat.count} lines into one row'
        : 'Show all ${repeat.count} lines';
    return SelectionContainer.disabled(
      child: Tooltip(
        message: tooltip,
        child: HoverBuilder(
          cursor: onPressed == null
              ? MouseCursor.defer
              : SystemMouseCursors.click,
          builder: (context, hovered) => GestureDetector(
            key: const ValueKey('log-repeat-chip'),
            behavior: HitTestBehavior.opaque,
            onTap: onPressed,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: theme.logBadgeFill(levelColor),
                borderRadius: BorderRadius.circular(3),
                border: Border.all(
                  color: hovered
                      ? levelColor.withValues(alpha: 0.5)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '×${repeat.count}',
                          style: TextStyle(
                            color: levelColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (span != null)
                          TextSpan(
                            text: ' over $span',
                            style: TextStyle(color: theme.tertiaryTextColor),
                          ),
                      ],
                    ),
                    style: monoStyle.copyWith(fontSize: fontSize, height: 1.3),
                    maxLines: 1,
                    softWrap: false,
                  ),
                  if (repeat.expanded) ...[
                    const SizedBox(width: 3),
                    Icon(
                      Icons.unfold_less_rounded,
                      size: fontSize + 2,
                      color: levelColor,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Message lines chip ──

/// The chip at the end of a message cut to the tab's lines per message:
/// "+12 lines" unfolds the whole message in place, "Show less" folds it back.
/// Not part of the text: a selection copies the message alone.
class const _MessageLinesChip({
  required final String text,
  required final bool expanded,
  required final Color levelColor,
  required final TextStyle monoStyle,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = context.eaglyTheme;
    final fontSize = (monoStyle.fontSize ?? 12) - 1;
    return SelectionContainer.disabled(
      child: Tooltip(
        message: expanded
            ? 'Show only the first lines of this message'
            : 'Show the whole message',
        child: HoverBuilder(
          cursor: SystemMouseCursors.click,
          builder: (context, hovered) => GestureDetector(
            key: const ValueKey('log-message-lines-chip'),
            behavior: HitTestBehavior.opaque,
            onTap: onPressed,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: theme.logBadgeFill(levelColor),
                borderRadius: BorderRadius.circular(3),
                border: Border.all(
                  color: hovered
                      ? levelColor.withValues(alpha: 0.5)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    expanded
                        ? Icons.unfold_less_rounded
                        : Icons.unfold_more_rounded,
                    size: fontSize + 2,
                    color: levelColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    text,
                    style: monoStyle.copyWith(
                      fontSize: fontSize,
                      height: 1.3,
                      color: theme.tertiaryTextColor,
                    ),
                    maxLines: 1,
                    softWrap: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Gridlines ──

/// The gridlines' colour: dimmed, but still visible. On dark backgrounds
/// `outlineVariant` is too close to the row colour, so a light tint of the
/// text colour is used instead.
@visibleForTesting
Color gridlineColor(ThemeData theme) {
  final scheme = theme.colorScheme;
  return theme.brightness == Brightness.dark
      ? scheme.onSurface.withValues(alpha: 0.16)
      : scheme.outlineVariant.withValues(alpha: 0.35);
}

/// Dimmed lines over a row: one along its bottom, and one through the
/// middle of each column gap. Painted over the row rather than laid out in
/// it, so they never change a row's height.
class _GridlinePainter extends CustomPainter {
  _GridlinePainter({required this.columnLines, required this.color});

  final List<double> columnLines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final bottom = size.height - 0.5;
    canvas.drawLine(Offset(0, bottom), Offset(size.width, bottom), paint);
    for (final x in columnLines) {
      if (x >= size.width) break;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_GridlinePainter old) =>
      old.color != color || !listEquals(old.columnLines, columnLines);
}
