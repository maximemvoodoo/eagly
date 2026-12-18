import 'log_filters.dart';
import 'log_framework.dart';
import 'log_level.dart';
import 'log_tab_settings.dart';

/// A device's live log tabs as View → Save Layout keeps them: each tab's
/// name, options and filter, which one was selected, and whether they were
/// side by side. Devices that open with the saved layout get these tabs back
/// (`LogSessionManager.restore`). Imported-file tabs are left out — the file
/// may be gone by then.
///
/// Stored as JSON. Reading is forgiving: a field that is missing or of the
/// wrong type takes its default, so an older or hand-edited preference never
/// keeps the logs from opening.
class const LogTabsSnapshot({
  required final List<LogTabSnapshot> tabs,
  final int selectedIndex = 0,
  final bool sideBySide = false,
}) {
  Map<String, Object?> toJson() => {
    'version': 1,
    'tabs': [for (final tab in tabs) tab.toJson()],
    'selected': selectedIndex,
    'sideBySide': sideBySide,
  };

  /// What [toJson] wrote; null when [json] holds no tab.
  static LogTabsSnapshot? fromJson(Object? json) {
    if (json is! Map) return null;
    final rawTabs = json['tabs'];
    if (rawTabs is! List) return null;
    final tabs = [
      for (final raw in rawTabs)
        if (raw is Map) LogTabSnapshot.fromJson(raw),
    ];
    if (tabs.isEmpty) return null;
    final selected = json['selected'];
    return LogTabsSnapshot(
      tabs: tabs,
      selectedIndex: selected is int && selected >= 0 && selected < tabs.length
          ? selected
          : 0,
      sideBySide: json['sideBySide'] == true,
    );
  }
}

/// One live tab in a [LogTabsSnapshot].
class const LogTabSnapshot({
  /// The name the user gave it; null for the default label.
  final String? name,
  required final LogTabSettings settings,
  required final LogFilters filters,
}) {
  Map<String, Object?> toJson() => {
    'name': ?name,
    'settings': _settingsToJson(settings),
    'filters': _filtersToJson(filters),
  };

  /// Reads one tab; options missing from [json] come from [defaults], the
  /// options a new tab would get.
  static LogTabSnapshot fromJson(Map json, {LogTabSettings? defaults}) {
    final name = json['name'];
    final settingsJson = json['settings'];
    final filtersJson = json['filters'];
    final settings = _settingsFromJson(
      settingsJson is Map ? settingsJson : const {},
      defaults,
    );
    return LogTabSnapshot(
      name: name is String && name.trim().isNotEmpty ? name.trim() : null,
      settings: settings,
      filters: filtersJson is Map
          ? _filtersFromJson(filtersJson, settings.selectedLogLevel)
          : LogFilters.empty(settings.selectedLogLevel),
    );
  }
}

// ── Settings ──────────────────────────────────────────────────────────────

Map<String, Object?> _settingsToJson(LogTabSettings s) => {
  'wrapText': s.wrapText,
  'autoScroll': s.autoScroll,
  'level': s.selectedLogLevel.code,
  'linesLimit': s.logLinesLimit,
  'hiddenColumns': s.hiddenColumns.toList()..sort(),
  'columnWidths': s.columnWidths,
  'collapseRepeats': s.collapseRepeats,
  'messageMaxLines': s.messageMaxLines,
  'richText': s.richText,
};

LogTabSettings _settingsFromJson(Map json, LogTabSettings? defaults) {
  T read<T>(String key, T fallback) {
    final value = json[key];
    return value is T ? value : fallback;
  }

  final level = json['level'];
  final hidden = json['hiddenColumns'];
  final widths = json['columnWidths'];
  final limit = json['linesLimit'];
  final maxLines = json['messageMaxLines'];
  return LogTabSettings(
    wrapText: read('wrapText', defaults?.wrapText ?? false),
    autoScroll: read('autoScroll', defaults?.autoScroll ?? true),
    selectedLogLevel: level is String
        ? LogLevel.fromStored(level)
        : defaults?.selectedLogLevel ?? LogLevel.verbose,
    logLinesLimit: limit is int && limit > 0
        ? limit
        : defaults?.logLinesLimit ?? 100000,
    hiddenColumns: hidden is List
        ? {
            for (final c in hidden)
              if (c is String) c,
          }
        : {...?defaults?.hiddenColumns},
    columnWidths: widths is Map
        ? {
            for (final e in widths.entries)
              if (e.key is String && e.value is num)
                e.key as String: (e.value as num).toDouble(),
          }
        : {...?defaults?.columnWidths},
    collapseRepeats: read('collapseRepeats', defaults?.collapseRepeats ?? true),
    messageMaxLines: maxLines is int && maxLines >= 0
        ? maxLines
        : defaults?.messageMaxLines ?? 0,
    richText: read('richText', defaults?.richText ?? true),
  );
}

// ── Filters ───────────────────────────────────────────────────────────────

Map<String, Object?> _filtersToJson(LogFilters f) => {
  'level': f.level.code,
  'message': _termsToJson(f.messageTerms),
  'any': _termsToJson(f.rawTerms),
  'package': _termsToJson(f.packageTerms),
  'pidTid': _termsToJson(f.pidTidTerms),
  'tag': _termsToJson(f.tagTerms),
  if (f.maxAge != null) 'maxAgeSeconds': f.maxAge!.inSeconds,
  'frameworks': [for (final fw in f.frameworks) fw.name],
  'excludedFrameworks': [for (final fw in f.excludedFrameworks) fw.name],
};

LogFilters _filtersFromJson(Map json, LogLevel fallbackLevel) {
  final level = json['level'];
  final age = json['maxAgeSeconds'];
  return LogFilters.fromTerms(
    level: level is String ? LogLevel.fromStored(level) : fallbackLevel,
    messageTerms: _termsFromJson(json['message']),
    rawTerms: _termsFromJson(json['any']),
    packageTerms: _termsFromJson(json['package']),
    pidTidTerms: _termsFromJson(json['pidTid']),
    tagTerms: _termsFromJson(json['tag']),
    maxAge: age is int && age > 0 ? Duration(seconds: age) : null,
    frameworks: _frameworksFromJson(json['frameworks']),
    excludedFrameworks: _frameworksFromJson(json['excludedFrameworks']),
  );
}

List<Map<String, Object?>> _termsToJson(List<FilterTerm> terms) => [
  for (final t in terms)
    {
      'value': t.value,
      if (t.mode != FilterMatchMode.contains) 'mode': t.mode.name,
      if (t.negate) 'negate': true,
    },
];

List<FilterTerm> _termsFromJson(Object? json) {
  if (json is! List) return const [];
  return [
    for (final raw in json)
      if (raw is Map && raw['value'] is String)
        FilterTerm(
          raw['value'] as String,
          mode:
              FilterMatchMode.values.asNameMap()[raw['mode']] ??
              FilterMatchMode.contains,
          negate: raw['negate'] == true,
        ),
  ];
}

Set<LogFramework> _frameworksFromJson(Object? json) {
  if (json is! List) return const {};
  final byName = LogFramework.values.asNameMap();
  return {
    for (final name in json)
      if (byName[name] case final framework?) framework,
  };
}
