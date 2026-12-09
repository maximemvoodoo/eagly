import 'log_level.dart';

class const LogTabSettings({
  required final bool wrapText,
  required final bool autoScroll,
  required final LogLevel selectedLogLevel,
  required final int logLinesLimit,
  required final Set<String> hiddenColumns,
  required final Map<String, double> columnWidths,

  /// Whether identical consecutive lines fold into one row with a count.
  final bool collapseRepeats = true,

  /// Most lines of a message a row shows; 0 shows them all.
  final int messageMaxLines = 0,

  /// Whether Unity rich-text tags (`<b>`, `<color=…>`, …) are rendered
  /// rather than shown as written.
  final bool richText = true,
}) {
  /// What the lines-per-message pickers offer; 0 is every line.
  static const messageMaxLinesChoices = [0, 1, 2, 3, 5, 10];

  LogTabSettings copyWith({
    bool? wrapText,
    bool? autoScroll,
    LogLevel? selectedLogLevel,
    int? logLinesLimit,
    Set<String>? hiddenColumns,
    Map<String, double>? columnWidths,
    bool? collapseRepeats,
    int? messageMaxLines,
    bool? richText,
  }) {
    return LogTabSettings(
      wrapText: wrapText ?? this.wrapText,
      autoScroll: autoScroll ?? this.autoScroll,
      selectedLogLevel: selectedLogLevel ?? this.selectedLogLevel,
      logLinesLimit: logLinesLimit ?? this.logLinesLimit,
      hiddenColumns: hiddenColumns != null
          ? Set.of(hiddenColumns)
          : Set.of(this.hiddenColumns),
      columnWidths: columnWidths != null
          ? Map.of(columnWidths)
          : Map.of(this.columnWidths),
      collapseRepeats: collapseRepeats ?? this.collapseRepeats,
      messageMaxLines: messageMaxLines ?? this.messageMaxLines,
      richText: richText ?? this.richText,
    );
  }
}
