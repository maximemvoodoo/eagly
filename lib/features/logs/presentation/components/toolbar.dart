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
/// all, export and import live in that menu only. Imported logs have
/// nothing to capture, so they show no primary controls.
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

    return FeatureViewHeader(
      title: 'Logs',
      tabs: LogTabStrip(logManager: logManager, onImportLog: onImportLog),
      closeTooltip: 'Close logs pane',
      onClose: onClose,
      primary: [
        if (!c.isImported) ...[
          ToolbarAction(
            icon: c.isRunning ? Icons.restart_alt_rounded : Icons.play_arrow,
            label: c.isRunning ? 'Restart' : 'Start',
            tooltip: !c.isConnected
                ? 'Device is disconnected'
                : c.isRunning
                ? 'Restart'
                : 'Start',
            onPressed: c.isConnected ? c.startLogcat : null,
          ),
          ToolbarAction(
            icon: c.isPaused ? Icons.play_arrow : Icons.pause,
            label: c.isPaused ? 'Resume' : 'Pause',
            tooltip: c.isRunning
                ? (c.isPaused ? 'Resume' : 'Pause')
                : 'Not running',
            isActive: c.isPaused,
            onPressed: c.isRunning ? c.togglePauseResume : null,
          ),
          ToolbarAction(
            icon: Icons.delete_outline,
            label: 'Clear logs',
            tooltip: c.hasLogs ? 'Clear logs' : 'No logs to clear',
            onPressed: c.hasLogs ? c.clearLogs : null,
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
          tooltip: c.wrapText ? 'Disable Wrap' : 'Enable Wrap',
          isActive: c.wrapText,
          onPressed: c.toggleWrapText,
        ),
        ToolbarAction(
          icon: c.autoScroll ? Icons.vertical_align_bottom : Icons.swipe_down,
          label: 'Auto-scroll',
          tooltip: c.autoScroll ? 'Auto-scroll ON' : 'Auto-scroll OFF',
          isActive: c.autoScroll,
          onPressed: c.toggleAutoScroll,
        ),
        ToolbarAction(
          icon: c.collapseRepeats ? Icons.unfold_less : Icons.unfold_more,
          label: 'Collapse repeats',
          tooltip: c.collapseRepeats
              ? 'Collapse repeats ON'
              : 'Collapse repeats OFF',
          isActive: c.collapseRepeats,
          onPressed: c.toggleCollapseRepeats,
        ),

        ToolbarAction(
          icon: Icons.vertical_split_outlined,
          label: logManager.showsSideBySide
              ? 'Show one tab at a time'
              : 'Show tabs side by side',
          tooltip: !logManager.canShowSideBySide
              ? 'Open a second tab to show tabs side by side'
              : logManager.showsSideBySide
              ? 'Show one tab at a time'
              : 'Show tabs side by side',
          isActive: logManager.showsSideBySide,
          onPressed: logManager.canShowSideBySide
              ? logManager.toggleSideBySide
              : null,
        ),
        _messageLinesAction(c),
        ToolbarAction(
          icon: Icons.format_color_text,
          label: 'Rich text',
          tooltip: c.richText
              ? 'Rich text ON (<b>, <i>, <color>, <size>)'
              : 'Rich text OFF: tags shown as written',
          isActive: c.richText,
          onPressed: c.toggleRichText,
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
      onPressed: () => c.setMessageMaxLines(next),
      barBuilder: (context, action) => PopupMenuButton<int>(
        tooltip: 'Lines per message: ${label(current)}',
        iconSize: FeatureViewHeader.iconSize,
        icon: Icon(
          action.icon,
          color: current > 0 ? Theme.of(context).colorScheme.primary : null,
        ),
        initialValue: current,
        onSelected: c.setMessageMaxLines,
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
