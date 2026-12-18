import 'package:flutter/material.dart';

import '../../../../presentation/components/feature_view.dart';
import '../../../../presentation/components/overflow_toolbar.dart';
import '../../log_controller.dart';
import '../../log_session_manager.dart';
import '../../data/models/log_tab_settings.dart';
import 'log_tab_strip.dart';

/// Header of the Logs pane — a standard [FeatureViewHeader] whose title
/// slot holds the log-tab strip. The capture controls (start/restart,
/// pause, clear) are its primary controls and never collapse; the view
/// toggles collapse into the overflow menu as the pane narrows, and copy
/// all, export and import live in that menu only.
///
/// Capture controls and view toggles act on every open tab; copy, export
/// and clearing the row selection act on the selected one. Imported logs
/// have nothing to capture, so with no live tab there are no primary
/// controls.
class const Toolbar({
  super.key,
  required final LogController controller,
  required final LogSessionManager logManager,
  required final VoidCallback? onImportLog,
  required final VoidCallback? onExport,
  required final VoidCallback? onCopyAll,
  required final VoidCallback? onClose,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final m = logManager;

    return FeatureViewHeader(
      title: 'Logs',
      tabs: LogTabStrip(logManager: logManager, onImportLog: onImportLog),
      closeTooltip: 'Close logs pane',
      onClose: onClose,
      // Capture controls and view options act on every open tab (see
      // "Toolbar actions" in LogSessionManager); a toggle shows the selected
      // tab's state and gives its new value to all.
      primary: [
        if (m.hasLiveTabs) ...[
          ToolbarAction(
            icon: m.anyRunning ? Icons.restart_alt_rounded : Icons.play_arrow,
            label: m.anyRunning ? 'Restart all tabs' : 'Start all tabs',
            tooltip: !m.canStartAny
                ? 'Device is disconnected'
                : m.anyRunning
                ? 'Restart all tabs'
                : 'Start all tabs',
            onPressed: m.canStartAny ? m.startAll : null,
          ),
          ToolbarAction(
            icon: m.allRunningPaused ? Icons.play_arrow : Icons.pause,
            label: m.allRunningPaused ? 'Resume all tabs' : 'Pause all tabs',
            tooltip: m.anyRunning
                ? (m.allRunningPaused ? 'Resume all tabs' : 'Pause all tabs')
                : 'Not running',
            isActive: m.allRunningPaused,
            onPressed: m.anyRunning ? m.togglePauseAll : null,
          ),
          ToolbarAction(
            icon: Icons.delete_outline,
            label: 'Clear all tabs',
            tooltip: m.anyHasLogs ? 'Clear all tabs' : 'No logs to clear',
            onPressed: m.anyHasLogs ? m.clearAll : null,
          ),
        ],
      ],
      actions: [
        // ── Deselect (only while rows are selected) ───────────────────
        if (c.hasSelectedRows)
          ToolbarAction(
            icon: Icons.deselect_outlined,
            label: 'Clear selected rows',
            onPressed: c.clearSelectedRows,
          ),

        // ── Wrap / auto-scroll / repeats (search lives in the filter row) ─
        ToolbarAction(
          icon: c.wrapText ? Icons.wrap_text : Icons.notes,
          label: 'Wrap long lines',
          tooltip: c.wrapText
              ? 'Disable wrap in all tabs'
              : 'Enable wrap in all tabs',
          isActive: c.wrapText,
          onPressed: () => m.setWrapTextForAll(!c.wrapText),
        ),
        ToolbarAction(
          icon: c.autoScroll ? Icons.vertical_align_bottom : Icons.swipe_down,
          label: 'Auto-scroll',
          tooltip: c.autoScroll
              ? 'Auto-scroll ON (all tabs)'
              : 'Auto-scroll OFF (all tabs)',
          isActive: c.autoScroll,
          onPressed: () => m.setAutoScrollForAll(!c.autoScroll),
        ),
        ToolbarAction(
          icon: c.collapseRepeats ? Icons.unfold_less : Icons.unfold_more,
          label: 'Collapse repeats',
          tooltip: c.collapseRepeats
              ? 'Collapse repeats ON (all tabs)'
              : 'Collapse repeats OFF (all tabs)',
          isActive: c.collapseRepeats,
          onPressed: () => m.setCollapseRepeatsForAll(!c.collapseRepeats),
        ),

        ToolbarAction(
          icon: Icons.vertical_split_outlined,
          label: m.showsSideBySide
              ? 'Show one tab at a time'
              : 'Show tabs side by side',
          tooltip: !m.canShowSideBySide
              ? 'Open a second tab to show tabs side by side'
              : m.showsSideBySide
              ? 'Show one tab at a time'
              : 'Show tabs side by side',
          isActive: m.showsSideBySide,
          onPressed: m.canShowSideBySide ? m.toggleSideBySide : null,
        ),
        _messageLinesAction(c),
        ToolbarAction(
          icon: Icons.format_color_text,
          label: 'Rich text',
          tooltip: c.richText
              ? 'Rich text ON in all tabs (<b>, <i>, <color>, <size>)'
              : 'Rich text OFF in all tabs: tags shown as written',
          isActive: c.richText,
          onPressed: () => m.setRichTextForAll(!c.richText),
        ),

        // ── Menu only: copy everything, export, import ────────────────
        // Row selection mode is the checklist button on the column header.
        ToolbarAction(
          icon: Icons.copy_all_outlined,
          label: 'Copy all logs',
          tooltip: c.hasAnyCachedLogs ? 'Copy all logs' : 'No logs to copy',
          onPressed: c.hasAnyCachedLogs ? onCopyAll : null,
          dividerBefore: true,
          menuOnly: true,
        ),
        ToolbarAction(
          icon: Icons.upload_outlined,
          label: 'Export logs',
          onPressed: onExport,
          menuOnly: true,
        ),
        ToolbarAction(
          icon: Icons.download_outlined,
          label: 'Import log file',
          onPressed: onImportLog,
          menuOnly: true,
        ),
      ],
    );
  }

  /// A lines-per-message picker in the bar, like the Unity console's
  /// "Log Entry" menu; in the overflow menu, where an action can't open a
  /// submenu, the entry steps to the next choice instead.
  ToolbarAction _messageLinesAction(LogController c) {
    const choices = LogTabSettings.messageMaxLinesChoices;
    final current = c.messageMaxLines;
    final index = choices.indexOf(current);
    final next = choices[(index + 1) % choices.length];
    String label(int lines) => switch (lines) {
      0 => 'All lines',
      1 => '1 line',
      _ => '$lines lines',
    };
    return ToolbarAction(
      icon: Icons.format_line_spacing,
      label: 'Lines per message: ${label(current)}',
      isActive: current > 0,
      onPressed: () => logManager.setMessageMaxLinesForAll(next),
      barBuilder: (context, action) => PopupMenuButton<int>(
        tooltip: 'Lines per message: ${label(current)}',
        iconSize: FeatureViewHeader.iconSize,
        icon: Icon(
          action.icon,
          color: current > 0 ? Theme.of(context).colorScheme.primary : null,
        ),
        initialValue: current,
        onSelected: logManager.setMessageMaxLinesForAll,
        itemBuilder: (context) => [
          for (final lines in choices)
            CheckedPopupMenuItem(
              value: lines,
              checked: lines == current,
              child: Text(label(lines)),
            ),
        ],
      ),
    );
  }
}
