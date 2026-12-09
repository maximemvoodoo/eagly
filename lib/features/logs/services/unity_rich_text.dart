import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

/// How a piece of rich text is styled: the Unity console's tags, `<b>`,
/// `<i>`, `<color=…>` and `<size=…>`, nested. Null [color] and [size] keep
/// the row's own.
@immutable
class const RichTextAttributes({
  final bool bold = false,
  final bool italic = false,
  final Color? color,
  final double? size,
}) {
  static const plain = RichTextAttributes();

  bool get isPlain => !bold && !italic && color == null && size == null;

  @override
  bool operator ==(Object other) =>
      other is RichTextAttributes &&
      other.bold == bold &&
      other.italic == italic &&
      other.color == color &&
      other.size == size;

  @override
  int get hashCode => Object.hash(bold, italic, color, size);

  @override
  String toString() =>
      'RichTextAttributes(bold: $bold, italic: $italic, color: $color, '
      'size: $size)';
}

/// A message with its markup taken out: [text] is what is shown, and each
/// run `(end, attributes)` styles it up to `end`, the last ending at
/// `text.length`.
@immutable
class const RichTextResult({
  required final String text,
  required final List<(int, RichTextAttributes)> runs,
});

/// Unity's rich text, as its console renders it: `<b>`, `<i>`,
/// `<color=red>` / `<color=#ff8800>` and `<size=20>`, nested in any depth.
///
/// A tag only counts when it is closed by its own closing tag, innermost
/// first; anything else — an unclosed tag, a stray `</b>`, crossed tags, a
/// colour that doesn't parse, a tag Unity doesn't style in the console — is
/// left in the text as it was written, so a line that merely contains a `<`
/// reads unchanged.
abstract final class UnityRichText {
  static final RegExp _tagPattern = RegExp(
    r'<(/?)([a-zA-Z]+)(?:=([^<>]*))?>',
  );

  /// [message] as rich text, or null when it has no tag that styles
  /// anything — the caller then shows the message as it is.
  static RichTextResult? parse(String message) {
    if (!message.contains('<')) return null;

    final tags = <_Tag>[];
    for (final match in _tagPattern.allMatches(message)) {
      final tag = _Tag.from(match);
      if (tag != null) tags.add(tag);
    }
    if (tags.isEmpty) return null;

    // Pair each closing tag with the innermost open one of its name; any
    // other closing tag stays text, and so does every opening tag left
    // without a partner.
    final open = <_Tag>[];
    var paired = 0;
    for (final tag in tags) {
      if (!tag.closing) {
        open.add(tag);
      } else if (open.isNotEmpty && open.last.name == tag.name) {
        open.removeLast().paired = true;
        tag.paired = true;
        paired++;
      }
    }
    if (paired == 0) return null;

    final text = StringBuffer();
    final runs = <(int, RichTextAttributes)>[];
    final stack = <_Tag>[];
    var current = RichTextAttributes.plain;
    var cursor = 0;

    void restyle() {
      final next = _attributesOf(stack);
      if (next == current) return;
      if (text.isNotEmpty &&
          (runs.isEmpty || runs.last.$1 < text.length)) {
        runs.add((text.length, current));
      }
      current = next;
    }

    for (final tag in tags) {
      if (!tag.paired) continue;
      text.write(message.substring(cursor, tag.start));
      cursor = tag.end;
      if (tag.closing) {
        stack.removeLast();
      } else {
        stack.add(tag);
      }
      restyle();
    }
    text.write(message.substring(cursor));

    final result = text.toString();
    if (runs.isEmpty || runs.last.$1 < result.length) {
      runs.add((result.length, current));
    }
    return RichTextResult(text: result, runs: runs);
  }

  static RichTextAttributes _attributesOf(List<_Tag> stack) {
    var bold = false;
    var italic = false;
    Color? color;
    double? size;
    for (final tag in stack) {
      switch (tag.name) {
        case 'b':
          bold = true;
        case 'i':
          italic = true;
        case 'color':
          color = tag.color;
        case 'size':
          size = tag.size;
      }
    }
    return RichTextAttributes(
      bold: bold,
      italic: italic,
      color: color,
      size: size,
    );
  }

  /// Unity's named colours (its rich-text documentation), plus `gray`.
  static const Map<String, Color> namedColors = {
    'aqua': Color(0xFF00FFFF),
    'black': Color(0xFF000000),
    'blue': Color(0xFF0000FF),
    'brown': Color(0xFFA52A2A),
    'cyan': Color(0xFF00FFFF),
    'darkblue': Color(0xFF0000A0),
    'fuchsia': Color(0xFFFF00FF),
    'green': Color(0xFF008000),
    'grey': Color(0xFF808080),
    'gray': Color(0xFF808080),
    'lightblue': Color(0xFFADD8E6),
    'lime': Color(0xFF00FF00),
    'magenta': Color(0xFFFF00FF),
    'maroon': Color(0xFF800000),
    'navy': Color(0xFF000080),
    'olive': Color(0xFF808000),
    'orange': Color(0xFFFFA500),
    'purple': Color(0xFF800080),
    'red': Color(0xFFFF0000),
    'silver': Color(0xFFC0C0C0),
    'teal': Color(0xFF008080),
    'white': Color(0xFFFFFFFF),
    'yellow': Color(0xFFFFFF00),
  };

  /// `red`, `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`; null otherwise.
  @visibleForTesting
  static Color? parseColor(String value) {
    final v = value.trim().toLowerCase();
    final named = namedColors[v];
    if (named != null) return named;
    if (!v.startsWith('#')) return null;
    var hex = v.substring(1);
    if (!RegExp(r'^[0-9a-f]+$').hasMatch(hex)) return null;
    if (hex.length == 3 || hex.length == 4) {
      hex = hex.split('').map((c) => '$c$c').join();
    }
    if (hex.length == 6) hex = '${hex}ff';
    if (hex.length != 8) return null;
    final rgba = int.parse(hex, radix: 16);
    // #rrggbbaa → 0xaarrggbb
    return Color(((rgba & 0xFF) << 24) | (rgba >> 8));
  }

  /// `20`, `20px` or `12.5`; null for anything else or a size of zero.
  static double? _parseSize(String value) {
    var v = value.trim().toLowerCase();
    if (v.endsWith('px')) v = v.substring(0, v.length - 2);
    final size = double.tryParse(v);
    if (size == null || size <= 0 || !size.isFinite) return null;
    return size;
  }
}

class _Tag {
  _Tag._({
    required this.start,
    required this.end,
    required this.name,
    required this.closing,
    this.color,
    this.size,
  });

  final int start;
  final int end;
  final String name;
  final bool closing;
  final Color? color;
  final double? size;
  bool paired = false;

  /// The tag [match] spells, or null when it isn't one the console styles or
  /// its value doesn't parse — then it is plain text.
  static _Tag? from(RegExpMatch match) {
    final closing = match.group(1) == '/';
    final name = match.group(2)!.toLowerCase();
    final rawValue = match.group(3);
    final value = rawValue == null ? null : _unquote(rawValue);

    _Tag make({Color? color, double? size}) => _Tag._(
      start: match.start,
      end: match.end,
      name: name,
      closing: closing,
      color: color,
      size: size,
    );

    if (closing) {
      if (rawValue != null) return null;
      return const {'b', 'i', 'color', 'size'}.contains(name) ? make() : null;
    }
    switch (name) {
      case 'b' || 'i':
        return rawValue == null ? make() : null;
      case 'color':
        final color = value == null ? null : UnityRichText.parseColor(value);
        return color == null ? null : make(color: color);
      case 'size':
        final size = value == null ? null : UnityRichText._parseSize(value);
        return size == null ? null : make(size: size);
      default:
        return null;
    }
  }

  static String _unquote(String value) {
    final v = value.trim();
    if (v.length >= 2 &&
        (v.startsWith('"') && v.endsWith('"') ||
            v.startsWith("'") && v.endsWith("'"))) {
      return v.substring(1, v.length - 1);
    }
    return v;
  }
}
