import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../presentation/components/app_icon_button.dart';
import '../../../../presentation/components/split_handle.dart';
import '../../../../presentation/theme/app_theme.dart';

/// Log tabs in columns, side by side, split by handles that resize the
/// columns either side of them. One column per entry of [keys], each built
/// by [columnBuilder] and kept by its key, so closing a tab leaves the
/// others' lists — their scroll and text selection — as they were.
class const LogSideBySide({
  super.key,
  required final List<Key> keys,
  required final IndexedWidgetBuilder columnBuilder,
}) extends StatefulWidget {
  /// The narrowest share of the width a column can be dragged down to.
  static const double minFraction = 0.1;

  @override
  State<LogSideBySide> createState() => _LogSideBySideState();
}

class _LogSideBySideState extends State<LogSideBySide> {
  /// Each column's share of the width, by key; they add up to 1.
  final Map<Key, double> _fractions = {};

  /// Shares for the columns there are now: kept for the ones that stay, and
  /// shared out evenly again when a column comes or goes.
  List<double> _currentFractions() {
    final keys = widget.keys;
    final sameColumns =
        _fractions.length == keys.length && keys.every(_fractions.containsKey);
    if (!sameColumns) {
      _fractions
        ..clear()
        ..addEntries(keys.map((key) => MapEntry(key, 1 / keys.length)));
    }
    return [for (final key in keys) _fractions[key]!];
  }

  /// Moves [delta] of the width from the column right of handle [index] to
  /// the one left of it (or back, when negative), neither going below
  /// [LogSideBySide.minFraction].
  void _resize(int index, double delta) {
    final left = widget.keys[index];
    final right = widget.keys[index + 1];
    final pair = _fractions[left]! + _fractions[right]!;
    final nextLeft = (_fractions[left]! + delta)
        .clamp(
          LogSideBySide.minFraction,
          math.max(LogSideBySide.minFraction, pair - LogSideBySide.minFraction),
        )
        .toDouble();
    setState(() {
      _fractions[left] = nextLeft;
      _fractions[right] = pair - nextLeft;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fractions = _currentFractions();
    final count = widget.keys.length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = math.max(
          0.0,
          constraints.maxWidth - SplitHandle.width * (count - 1),
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0)
                SplitHandle(
                  onDrag: available <= 0
                      ? (_) {}
                      : (dx) => _resize(i - 1, dx / available),
                ),
              // Floored, so rounding never makes the row overflow.
              SizedBox(
                key: widget.keys[i],
                width: (available * fractions[i]).floorToDouble(),
                child: widget.columnBuilder(context, i),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// One tab's column in [LogSideBySide]: a slim title bar naming the tab —
/// accented while it is the selected one, which the pane's header drives —
/// over [children]. A press anywhere in it selects the tab; a double-click
/// on the name renames it, a right-click opens the tab's menu.
class const LogSideBySideColumn({
  super.key,
  required final String label,
  required final bool isImported,
  required final bool selected,
  required final VoidCallback onSelect,
  required final VoidCallback onRename,
  required final ValueChanged<Offset> onContextMenu,
  required final VoidCallback? onClose,
  required final List<Widget> children,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final theme = context.eaglyTheme;
    final accent = isImported ? cs.tertiary : cs.primary;
    final foreground = selected ? accent : theme.secondaryTextColor;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!selected) onSelect();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            key: const ValueKey('log-column-title'),
            behavior: HitTestBehavior.opaque,
            onDoubleTap: onRename,
            onSecondaryTapUp: (details) =>
                onContextMenu(details.globalPosition),
            child: Tooltip(
              message: '$label\nDouble-click to rename',
              waitDuration: const Duration(milliseconds: 600),
              child: Container(
                height: 26,
                padding: const EdgeInsets.only(left: 10, right: 4),
                decoration: BoxDecoration(
                  color: selected
                      ? accent.withValues(alpha: 0.08)
                      : Colors.transparent,
                  border: Border(
                    top: BorderSide(
                      color: selected ? accent : Colors.transparent,
                      width: 2,
                    ),
                    bottom: BorderSide(color: cs.outlineVariant),
                  ),
                ),
                child: Row(
                  children: [
                    if (isImported) ...[
                      Icon(
                        Icons.description_outlined,
                        size: 12,
                        color: foreground,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: foreground,
                        ),
                      ),
                    ),
                    if (onClose != null)
                      AppIconButton(
                        tooltip: 'Close tab',
                        onPressed: onClose,
                        iconSize: 12,
                        padding: 2,
                        color: foreground,
                        icon: Icons.close,
                      ),
                  ],
                ),
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}
