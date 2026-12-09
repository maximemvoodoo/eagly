import 'package:flutter/material.dart';

import '../../../../presentation/components/pane_tab_strip.dart';
import '../../log_session_manager.dart';
import 'log_tab_actions.dart';

/// Horizontally scrolling strip of log tabs, with a trailing "+" button for
/// new live tabs (or imports, in the imports-only workspace). An imported
/// file's tab is marked and tinted apart from the live ones.
///
/// A double-click on a tab renames it; its right-click menu renames it,
/// shows the tabs side by side or closes it.
class const LogTabStrip({
  super.key,
  required final LogSessionManager logManager,

  /// Used by the trailing "+" button in the imports-only workspace, where new
  /// tabs come from importing a file rather than starting a live capture.
  final VoidCallback? onImportLog,

  /// The time a click happens at, for spotting double-clicks; tests pass a
  /// clock they control.
  final DateTime Function() now = DateTime.now,
}) extends StatefulWidget {
  /// Two clicks on one tab within this read as a double-click.
  static const doubleClickTimeout = Duration(milliseconds: 400);

  @override
  State<LogTabStrip> createState() => _LogTabStripState();
}

class _LogTabStripState extends State<LogTabStrip> {
  // A double-click is spotted by hand rather than with onDoubleTap, which
  // would hold back every single click — switching tabs — until the
  // double-click window had passed.
  Object? _lastTappedTab;
  DateTime? _lastTapAt;

  void _handleTap(int index) {
    final manager = widget.logManager;
    final tab = manager.tabs[index];
    final now = widget.now();
    final isDoubleClick =
        identical(tab, _lastTappedTab) &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!) <= LogTabStrip.doubleClickTimeout;
    _lastTappedTab = isDoubleClick ? null : tab;
    _lastTapAt = isDoubleClick ? null : now;
    manager.selectTab(index);
    if (isDoubleClick) promptRenameLogTab(context, manager, index);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.logManager,
      builder: (context, _) {
        final manager = widget.logManager;
        return PaneTabStrip(
          // ── + New log tab (or import, in the imports-only workspace) ─
          addTooltip: manager.isImportsOnly ? 'Import log file' : 'New log tab',
          onAdd: manager.isImportsOnly
              ? widget.onImportLog
              : manager.addLiveTab,
          tabs: [
            for (final (i, tab) in manager.tabs.indexed)
              PaneTabChip(
                key: ObjectKey(tab),
                label: manager.labelFor(i),
                tooltip: '${manager.labelFor(i)}\nDouble-click to rename',
                selected: i == manager.selectedIndex,
                maxLabelWidth: 90,
                leading: tab.isImported
                    ? const Icon(Icons.description_outlined)
                    : null,
                selectedColor: tab.isImported
                    ? cs.tertiaryContainer.withValues(alpha: 0.8)
                    : null,
                selectedForeground: tab.isImported
                    ? cs.onTertiaryContainer
                    : null,
                onTap: () => _handleTap(i),
                onContextMenu: (position) =>
                    showLogTabMenu(context, position, manager, i),
                onClose: manager.canClose(i) ? () => manager.closeTab(i) : null,
              ),
          ],
        );
      },
    );
  }
}
