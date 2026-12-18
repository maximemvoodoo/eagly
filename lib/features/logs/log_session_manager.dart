import 'dart:async';

import 'data/models/log_entry.dart';
import 'data/models/log_tabs_snapshot.dart';
import 'services/log_file_service.dart';
import '../../services/preferences_service.dart';
import '../../session/device_session_controller.dart';
import '../../session/tab_list_manager.dart';
import 'log_controller.dart';

/// Manages the ordered list of log tabs (live + imported) for one device
/// session. The first live tab is permanent; additional live or imported tabs
/// can be added and closed freely.
class LogSessionManager extends TabListManager<LogController> {
  new({required this._session}) : _importsOnly = false {
    appendTab(_createLiveTab(), notify: false);
  }

  /// Creates a manager with no permanent live tab, for the device-less
  /// "Imported Logs" workspace. Tabs are added via [addImportedEntries]; the
  /// first imported tab becomes permanent.
  new importsOnly({required this._session}) : _importsOnly = true;

  final DeviceSessionController _session;

  /// When true there is no permanent live tab — every tab is an imported file.
  final bool _importsOnly;

  LogController? get selectedTab => tabCount == 0 ? null : tabAt(selectedIndex);

  /// True for the device-less "Imported Logs" workspace, which has no live
  /// capture — new tabs come from importing files, not [addLiveTab].
  bool get isImportsOnly => _importsOnly;

  /// Whether every tab is shown at once, side by side, rather than only the
  /// selected one. Only takes effect with two tabs or more ([showsSideBySide]),
  /// and turns itself off when closing leaves one.
  bool get sideBySide => _sideBySide;
  bool _sideBySide = false;

  /// Whether the pane shows its tabs side by side right now.
  bool get showsSideBySide => _sideBySide && tabCount > 1;

  /// Whether [toggleSideBySide] can turn side by side on.
  bool get canShowSideBySide => tabCount > 1;

  void toggleSideBySide() {
    if (!_sideBySide && !canShowSideBySide) return;
    _sideBySide = !_sideBySide;
    notifyChanged();
  }

  @override
  void closeTab(int index) {
    super.closeTab(index);
    if (_sideBySide && tabCount < 2) {
      _sideBySide = false;
      notifyChanged();
    }
  }

  /// Names the tab at [index]; a blank [name] gives it back its default
  /// label.
  void renameTab(int index, String? name) {
    if (index < 0 || index >= tabCount) return;
    final trimmed = name?.trim();
    final next = trimmed == null || trimmed.isEmpty ? null : trimmed;
    final tab = tabAt(index);
    if (tab.customName == next) return;
    tab.customName = next;
    notifyChanged();
  }

  /// The label the tab at [index] has without a name of its own.
  String defaultLabelFor(int index) {
    final tab = tabAt(index);
    if (tab.isImported) {
      final name = tab.importedFileName ?? 'Imported';
      final dot = name.lastIndexOf('.');
      return dot > 0 ? name.substring(0, dot) : name;
    }
    // Rank among live-only tabs to decide whether to show a number.
    final liveRank = tabs
        .sublist(0, index + 1)
        .where((t) => !t.isImported)
        .length;
    return liveRank <= 1 ? 'Logs' : 'Logs $liveRank';
  }

  /// Human-readable label for the tab at [index]: the name the user gave it,
  /// or [defaultLabelFor].
  String labelFor(int index) =>
      tabAt(index).customName ?? defaultLabelFor(index);

  // ── Toolbar actions: applied to every open tab ─────────────────────────
  //
  // The buttons on the right of the Logs header act on all tabs at once, so
  // tabs shown side by side stay alike. A toggle takes its new value from
  // the selected tab and gives that same value to every tab.

  /// The tabs that capture from the device (not imported files).
  Iterable<LogController> get liveTabs => tabs.where((t) => !t.isImported);

  bool get hasLiveTabs => liveTabs.isNotEmpty;

  /// Whether any live tab can start (or restart) capturing.
  bool get canStartAny => liveTabs.any((t) => t.isConnected);

  /// Whether any live tab is capturing (running or paused).
  bool get anyRunning => liveTabs.any((t) => t.isRunning);

  /// Whether every capturing tab is paused — the header then offers Resume.
  bool get allRunningPaused {
    final running = liveTabs.where((t) => t.isRunning);
    return running.isNotEmpty && running.every((t) => t.isPaused);
  }

  /// Whether any tab has lines to clear.
  bool get anyHasLogs => liveTabs.any((t) => t.hasLogs);

  /// Starts, or restarts, capture in every connected live tab.
  void startAll() {
    for (final tab in liveTabs) {
      if (tab.isConnected) unawaited(tab.startLogcat());
    }
  }

  /// Pauses every capturing tab, or resumes them all when all are paused.
  void togglePauseAll() {
    final pause = !allRunningPaused;
    for (final tab in liveTabs) {
      tab.setPaused(pause);
    }
  }

  /// Clears the lines of every live tab.
  void clearAll() {
    for (final tab in liveTabs) {
      if (tab.hasLogs) tab.clearLogs();
    }
  }

  void setWrapTextForAll(bool value) {
    for (final tab in tabs) {
      tab.setWrapText(value);
    }
  }

  void setAutoScrollForAll(bool value) {
    for (final tab in tabs) {
      tab.setAutoScroll(value);
    }
  }

  void setCollapseRepeatsForAll(bool value) {
    for (final tab in tabs) {
      tab.setCollapseRepeats(value);
    }
  }

  void setMessageMaxLinesForAll(int lines) {
    for (final tab in tabs) {
      tab.setMessageMaxLines(lines);
    }
  }

  void setRichTextForAll(bool value) {
    for (final tab in tabs) {
      tab.setRichText(value);
    }
  }

  /// Whether the tab at [index] can be closed. In the imports-only workspace
  /// at least one tab is always kept (the first imported file is permanent).
  /// Otherwise imported tabs are always closable and a live tab is closable
  /// when there is more than one live tab.
  @override
  bool canClose(int index) {
    if (index < 0 || index >= tabCount) return false;
    if (_importsOnly) return tabCount > 1;
    if (tabAt(index).isImported) return true;
    return tabs.where((t) => !t.isImported).length > 1;
  }

  // ── Saved with the layout ──────────────────────────────────────────────

  /// The live tabs as View → Save Layout keeps them; null in the
  /// imports-only workspace.
  LogTabsSnapshot? snapshot() {
    if (_importsOnly) return null;
    final live = liveTabs.toList();
    if (live.isEmpty) return null;
    final selected = selectedTab;
    final selectedLive = selected == null ? -1 : live.indexOf(selected);
    return LogTabsSnapshot(
      tabs: [
        for (final tab in live)
          LogTabSnapshot(
            name: tab.customName,
            settings: tab.settings,
            filters: tab.filter.state,
          ),
      ],
      selectedIndex: selectedLive < 0 ? 0 : selectedLive,
      sideBySide: _sideBySide && live.length > 1,
    );
  }

  /// Gives the live tabs the names, options and filters of [snapshot],
  /// opening more live tabs when it has more. Meant for a device that is
  /// opening, before [activateFirst]: the extra tabs start capturing here,
  /// the first one when [activateFirst] runs.
  void restore(LogTabsSnapshot snapshot) {
    if (isDisposed || _importsOnly || snapshot.tabs.isEmpty) return;
    final first = liveTabs.firstOrNull;
    if (first == null) return;
    final saved = snapshot.tabs.first;
    first.restoreState(
      settings: saved.settings,
      filters: saved.filters,
      name: saved.name,
    );
    for (final saved in snapshot.tabs.skip(1)) {
      final tab = LogController(_session, initialSettings: saved.settings)
        ..restoreState(
          settings: saved.settings,
          filters: saved.filters,
          name: saved.name,
        );
      appendTab(tab, notify: false);
      tab.activate();
    }
    final live = liveTabs.toList();
    final selected = live[snapshot.selectedIndex.clamp(0, live.length - 1)];
    selectTab(tabs.toList().indexOf(selected));
    _sideBySide = snapshot.sideBySide && tabCount > 1;
    notifyChanged();
  }

  /// Activates the first live tab — called once when the device session is
  /// first selected.
  void activateFirst() {
    if (tabCount > 0) tabAt(0).activate();
  }

  /// Opens a new live log tab and immediately starts capture. No-op in the
  /// imports-only workspace, which has no live capture.
  void addLiveTab() {
    if (isDisposed || _importsOnly) return;
    final tab = _createLiveTab();
    appendTab(tab);
    tab.activate();
  }

  /// Parses a log file ([path] re-opens a recent file; otherwise a picker is
  /// shown) and opens the result in a new imported tab. Returns the
  /// [LogImportResult] (may be cancelled).
  Future<LogImportResult> importLog({String? path}) async {
    if (isDisposed) return LogImportResult.cancelled();
    final result = await LogFileService.importLogs(path: path);
    if (!result.isSuccess) return result;

    addImportedEntries(result.logs!, result.fileName!);
    return result;
  }

  /// Opens already-parsed [entries] in a new imported tab and selects it.
  void addImportedEntries(List<LogEntry> entries, String fileName) {
    if (isDisposed) return;
    final tab = LogController.imported(
      _session,
      initialSettings: PreferencesService.defaultTabSettings,
    );
    tab.loadImportedEntries(entries, fileName);
    appendTab(tab);
  }

  LogController _createLiveTab() => LogController(
    _session,
    initialSettings: PreferencesService.defaultTabSettings,
  );
}
