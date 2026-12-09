import 'package:flutter/material.dart';

import '../../logs/data/models/log_message_color.dart';
import '../../logs/services/unity_rich_text.dart';
import '../../../services/preferences_service.dart';

/// Settings → Message colour: the base colour log messages are drawn in.
/// A swatch beside a menu of choices — light grey (the default), the
/// level's colour, a few presets, or any colour typed as hex. Warnings and
/// errors keep their level's colour whatever is picked.
class const LogMessageColorSetting({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LogMessageColor>(
      valueListenable: PreferencesService.logMessageColorListenable,
      builder: (context, current, _) {
        final brightness = Theme.of(context).brightness;
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            _Swatch(
              color: current.isByLevel
                  ? null
                  : current.custom ?? LogMessageColor.neutralColor(brightness),
            ),
            SizedBox(
              width: 200,
              // Controlled by [current], so a cancelled "Custom…" leaves
              // the menu on the colour still in use.
              child: DropdownButton<_Choice>(
                key: const ValueKey('log-message-color-menu'),
                value: _Choice.of(current),
                isExpanded: true,
                items: [
                  for (final choice in _Choice.all(current))
                    DropdownMenuItem(
                      value: choice,
                      child: Row(
                        spacing: 8,
                        children: [
                          _Swatch(color: choice.swatch(brightness), size: 12),
                          Flexible(
                            child: Text(
                              choice.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: (choice) async {
                  if (choice == null) return;
                  final picked = choice.isCustomPrompt
                      ? await _promptForHex(context, current)
                      : choice.value;
                  if (picked != null) {
                    PreferencesService.logMessageColor = picked;
                  }
                },
              ),
            ),
          ],
        );
      },
    );
  }

  /// Asks for a colour as hex (`#rgb`, `#rrggbb`, `#rrggbbaa`); null when
  /// cancelled.
  static Future<LogMessageColor?> _promptForHex(
    BuildContext context,
    LogMessageColor current,
  ) {
    return showDialog<LogMessageColor>(
      context: context,
      builder: (context) => _HexColorDialog(initial: current.custom),
    );
  }
}

/// One entry of the menu.
@immutable
class _Choice {
  const _Choice(this.label, this.value, {this.isCustomPrompt = false});

  final String label;

  /// What picking it sets; null for "Custom…", which asks first.
  final LogMessageColor? value;
  final bool isCustomPrompt;

  static const _neutral = _Choice(
    'Light grey (default)',
    LogMessageColor.neutral,
  );
  static const _byLevel = _Choice('By log level', LogMessageColor.byLevel);
  static const _customPrompt = _Choice('Custom…', null, isCustomPrompt: true);

  static List<_Choice> get _presets => [
    for (final (label, color) in LogMessageColor.presets)
      _Choice(label, LogMessageColor.custom(color)),
  ];

  /// The menu's entries; a custom colour that isn't a preset gets its own,
  /// so the menu can show it as picked.
  static List<_Choice> all(LogMessageColor current) {
    final presets = _presets;
    final isOtherCustom =
        current.isCustom && !presets.any((p) => p.value == current);
    return [
      _neutral,
      _byLevel,
      ...presets,
      if (isOtherCustom) _Choice(_hex(current.custom!), current),
      _customPrompt,
    ];
  }

  /// The entry that shows [current] as picked.
  static _Choice of(LogMessageColor current) =>
      all(current).firstWhere((c) => c.value == current);

  /// The colour its swatch shows; null draws the by-level stripes.
  Color? swatch(Brightness brightness) {
    final v = value;
    if (v == null || v.isByLevel) return null;
    return v.custom ?? LogMessageColor.neutralColor(brightness);
  }

  static String _hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  bool operator ==(Object other) =>
      other is _Choice &&
      other.value == value &&
      other.isCustomPrompt == isCustomPrompt;

  @override
  int get hashCode => Object.hash(value, isCustomPrompt);
}

/// A small rounded square of [color]; with none, the level colours side by
/// side, for "By log level".
class const _Swatch({final Color? color, final double size = 18})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        gradient: color != null
            ? null
            : const LinearGradient(
                colors: [
                  Color(0xFFA7C8FF),
                  Color(0xFF6EE7B7),
                  Color(0xFFFB923C),
                  Color(0xFFFCA5A5),
                ],
              ),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: cs.outlineVariant),
      ),
    );
  }
}

/// Asks for a colour in hex and shows it as it is typed.
class const _HexColorDialog({final Color? initial}) extends StatefulWidget {
  @override
  State<_HexColorDialog> createState() => _HexColorDialogState();
}

class _HexColorDialogState extends State<_HexColorDialog> {
  late final TextEditingController _field = TextEditingController(
    text: widget.initial == null ? '#' : _Choice._hex(widget.initial!),
  );

  Color? get _parsed {
    final text = _field.text.trim();
    return UnityRichText.parseColor(text.startsWith('#') ? text : '#$text');
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _submit() {
    final color = _parsed;
    if (color != null) {
      Navigator.of(context).pop(LogMessageColor.custom(color));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _parsed;
    return AlertDialog(
      title: const Text('Message colour'),
      content: SizedBox(
        width: 300,
        child: Row(
          spacing: 12,
          children: [
            _Swatch(color: color ?? Colors.transparent, size: 32),
            Expanded(
              child: TextField(
                key: const ValueKey('log-message-color-hex'),
                controller: _field,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Hex colour',
                  hintText: '#d4d4d8',
                  errorText: color == null && _field.text.length > 1
                      ? 'Use #rgb, #rrggbb or #rrggbbaa'
                      : null,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: color == null ? null : _submit,
          child: const Text('Use colour'),
        ),
      ],
    );
  }
}
