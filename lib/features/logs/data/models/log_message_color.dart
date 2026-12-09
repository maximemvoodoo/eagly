import 'package:flutter/material.dart';

import '../../../../presentation/theme/app_theme.dart';
import 'log_level.dart';

/// The colour a log row draws its message in (Settings → Message colour).
///
/// It is the *base* colour: verbose, debug and info lines take it, while
/// warnings and errors keep their level's colour so they still stand out.
/// Rich-text `<color>` tags paint over it.
@immutable
class LogMessageColor {
  const LogMessageColor._(this._mode, [this.custom]);

  /// A neutral grey: light on the dark theme, dark on the light one. The
  /// default.
  static const neutral = LogMessageColor._(_Mode.neutral);

  /// Every message in its level's colour (the original look).
  static const byLevel = LogMessageColor._(_Mode.byLevel);

  /// Every base message in [color].
  const LogMessageColor.custom(Color color) : this._(_Mode.custom, color);

  final _Mode _mode;

  /// The colour of a [LogMessageColor.custom]; null for the others.
  final Color? custom;

  bool get isNeutral => _mode == _Mode.neutral;
  bool get isByLevel => _mode == _Mode.byLevel;
  bool get isCustom => _mode == _Mode.custom;

  /// The neutral grey for [brightness].
  static Color neutralColor(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFFD4D4D8)
      : const Color(0xFF3F3F46);

  /// What the presets in Settings offer beside neutral and by-level.
  static const presets = <(String, Color)>[
    ('White', Color(0xFFFFFFFF)),
    ('Light green', Color(0xFF6EE7B7)),
    ('Cyan', Color(0xFF67E8F9)),
    ('Amber', Color(0xFFFCD34D)),
  ];

  /// The colour a message of [level] is drawn in.
  Color resolve(EaglyTheme theme, Brightness brightness, String level) {
    final levelColor = theme.logLevelColor(level);
    if (isByLevel || _keepsLevelColor(level)) return levelColor;
    return custom ?? neutralColor(brightness);
  }

  /// Warnings and worse keep their level's colour whatever the base.
  static bool _keepsLevelColor(String level) =>
      switch (LogLevel.fromStored(level).code) {
        'warning' || 'error' || 'fault' => true,
        _ => false,
      };

  /// As stored in preferences: `neutral`, `level` or `#aarrggbb`.
  String encode() => switch (_mode) {
    _Mode.neutral => 'neutral',
    _Mode.byLevel => 'level',
    _Mode.custom => '#${custom!.toARGB32().toRadixString(16).padLeft(8, '0')}',
  };

  /// [encode]'s output read back; anything unreadable is [neutral].
  static LogMessageColor decode(String? stored) {
    switch (stored) {
      case 'level':
        return byLevel;
      case null || 'neutral':
        return neutral;
    }
    final hex = stored.startsWith('#') ? stored.substring(1) : stored;
    final value = hex.length == 8 ? int.tryParse(hex, radix: 16) : null;
    return value == null ? neutral : LogMessageColor.custom(Color(value));
  }

  @override
  bool operator ==(Object other) =>
      other is LogMessageColor &&
      other._mode == _mode &&
      other.custom == custom;

  @override
  int get hashCode => Object.hash(_mode, custom);
}

enum _Mode { neutral, byLevel, custom }
