import 'package:flutter/material.dart';

import '../../../../presentation/components/context_menu.dart';
import '../../log_session_manager.dart';

/// Asks for a new name for the log tab at [index] and applies it. A blank
/// name gives the tab back its default label; Cancel changes nothing.
Future<void> promptRenameLogTab(
  BuildContext context,
  LogSessionManager manager,
  int index,
) async {
  if (index < 0 || index >= manager.tabs.length) return;
  final tab = manager.tabs[index];
  final name = await showDialog<String>(
    context: context,
    builder: (context) => _RenameLogTabDialog(
      current: manager.labelFor(index),
      defaultLabel: manager.defaultLabelFor(index),
    ),
  );
  if (name == null) return;
  // The tabs may have moved while the dialog was open; rename the same tab.
  final at = manager.tabs.indexOf(tab);
  if (at >= 0) manager.renameTab(at, name);
}

/// The rename dialog. It owns its text controller, so the field still has
/// one while the dialog animates closed.
class const _RenameLogTabDialog({
  required final String current,
  required final String defaultLabel,
}) extends StatefulWidget {
  @override
  State<_RenameLogTabDialog> createState() => _RenameLogTabDialogState();
}

class _RenameLogTabDialogState extends State<_RenameLogTabDialog> {
  late final TextEditingController _field =
      TextEditingController(text: widget.current)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.current.length,
        );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename log tab'),
      content: SizedBox(
        width: 320,
        child: TextField(
          key: const ValueKey('log-tab-name-field'),
          controller: _field,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(
            labelText: 'Tab name',
            hintText: widget.defaultLabel,
            helperText: 'Leave empty to use the default name',
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_field.text),
          child: const Text('Rename'),
        ),
      ],
    );
  }
}

/// Right-click menu for the log tab at [index]: rename it, show the tabs side
/// by side, close it.
Future<void> showLogTabMenu(
  BuildContext context,
  Offset globalPosition,
  LogSessionManager manager,
  int index,
) async {
  final tab = manager.tabs[index];
  final hasName = tab.customName != null;
  final action = await showMenu<_LogTabAction>(
    context: context,
    position: menuPositionAt(globalPosition),
    items: [
      const PopupMenuItem(
        value: _LogTabAction.rename,
        child: MenuRow(Icons.drive_file_rename_outline, 'Rename…'),
      ),
      if (hasName)
        const PopupMenuItem(
          value: _LogTabAction.resetName,
          child: MenuRow(Icons.undo, 'Reset name'),
        ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: _LogTabAction.sideBySide,
        enabled: manager.sideBySide || manager.canShowSideBySide,
        child: MenuRow(
          Icons.vertical_split_outlined,
          manager.showsSideBySide
              ? 'Show one tab at a time'
              : 'Show tabs side by side',
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: _LogTabAction.close,
        enabled: manager.canClose(index),
        child: const MenuRow(Icons.close, 'Close tab'),
      ),
    ],
  );
  if (action == null) return;
  final at = manager.tabs.indexOf(tab);
  if (at < 0) return;
  switch (action) {
    case _LogTabAction.rename:
      if (!context.mounted) return;
      await promptRenameLogTab(context, manager, at);
    case _LogTabAction.resetName:
      manager.renameTab(at, null);
    case _LogTabAction.sideBySide:
      manager.toggleSideBySide();
    case _LogTabAction.close:
      manager.closeTab(at);
  }
}

enum _LogTabAction { rename, resetName, sideBySide, close }
