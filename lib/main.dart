import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'entries/current_period.dart';
import 'entries/entry.dart';
import 'entries/entry_repository.dart';
import 'entries/history_summary.dart';
import 'entries/state_label_field.dart';
import 'entries/state_period.dart';
import 'entries/summary_screen.dart';
import 'insights/insight_dismissal.dart';
import 'insights/insight_repository.dart';
import 'insights/insights_screen.dart';
import 'l10n/app_localizations.dart';
import 'preferences/preferences_store.dart';
import 'portability/portability_screen.dart';
import 'reminders/reminder_channel.dart';
import 'reminders/reminder_settings.dart';

void main() => runApp(const GoodMoodApp());

class GoodMoodApp extends StatefulWidget {
  const GoodMoodApp({
    super.key,
    this.openStore,
    this.insightStore,
    this.insightDismissalStore,
    this.preferencesStore,
  });

  final Future<EntryStore> Function()? openStore;
  final InsightStore? insightStore;
  final InsightDismissalStore? insightDismissalStore;
  final PreferencesStore? preferencesStore;

  @override
  State<GoodMoodApp> createState() => _GoodMoodAppState();
}

class _GoodMoodAppState extends State<GoodMoodApp> {
  late final PreferencesStore? store =
      widget.preferencesStore ??
      (widget.openStore == null ? const SqlitePreferencesStore() : null);
  late final Future<void> _initialPreferencesRead;
  AppPreferences preferences = const AppPreferences();
  bool loading = true;
  bool readError = false;
  bool saving = false;
  AppPreferences? failedWrite;
  final historyKey = GlobalKey<_HistoryScreenState>();
  final navigatorKey = GlobalKey<NavigatorState>();
  late final routeObserver = _RootRouteObserver(_openReminder);
  String? pendingReminder;
  int reminderGeneration = 0;
  bool get remindersEnabled =>
      !kIsWeb &&
      widget.openStore == null &&
      defaultTargetPlatform == TargetPlatform.android;

  Future<void> _takeReminder() async {
    try {
      final launch = await takeReminderLaunch();
      if (launch != null && mounted) {
        reminderGeneration++;
        pendingReminder = launch;
        _openReminder();
      }
    } catch (_) {}
  }

  void _openReminder() {
    final launch = pendingReminder;
    if (launch == null || !mounted) return;
    if (launch == 'diary' &&
        routeObserver.current?.settings.name == '/new-entry') {
      pendingReminder = null;
      return;
    }
    if (navigatorKey.currentState == null) return;
    if (navigatorKey.currentState?.canPop() != false) {
      if (launch == 'insight') pendingReminder = null;
      return;
    }
    final history = historyKey.currentState;
    if (history == null || history.loading) return;
    pendingReminder = null;
    if (history.store == null) return;
    if (launch == 'diary') {
      history._newEntry();
    } else if (history.selectedTab == 0) {
      final generation = reminderGeneration;
      final routeVersion = routeObserver.version;
      history._openReminderInsight(
        () =>
            mounted &&
            generation == reminderGeneration &&
            routeVersion == routeObserver.version &&
            navigatorKey.currentState?.canPop() == false,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _initialPreferencesRead = _read();
    if (remindersEnabled) {
      reminderChannel.setMethodCallHandler((call) async {
        if (call.method == 'reminderOpened') await _takeReminder();
      });
      _takeReminder();
    }
  }

  Future<void> _read() async {
    setState(() {
      loading = true;
      readError = false;
    });
    try {
      final value = await store?.read() ?? const AppPreferences();
      if (mounted) {
        setState(() => preferences = value);
      }
    } catch (_) {
      if (mounted) setState(() => readError = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _save(AppPreferences value) async {
    if (saving) return;
    setState(() {
      saving = true;
      failedWrite = null;
    });
    try {
      await store?.write(value);
      if (mounted) {
        setState(() => preferences = value);
      }
    } catch (_) {
      if (mounted) setState(() => failedWrite = value);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    if (remindersEnabled) reminderChannel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<EntryStore> _openDiary() async {
    await _initialPreferencesRead;
    return EntryRepository.open();
  }

  @override
  Widget build(BuildContext context) {
    return _PreferencesScope(
      state: this,
      child: MaterialApp(
        navigatorKey: navigatorKey,
        navigatorObservers: [routeObserver],
        debugShowCheckedModeBanner: false,
        onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: switch (preferences.language) {
          AppLanguage.system => null,
          AppLanguage.russian => const Locale('ru'),
          AppLanguage.english => const Locale('en'),
        },
        localeListResolutionCallback: (locales, supported) =>
            locales != null &&
                locales.isNotEmpty &&
                locales.first.languageCode == 'ru'
            ? const Locale('ru')
            : const Locale('en'),
        theme: _diaryTheme(Brightness.light),
        darkTheme: _diaryTheme(Brightness.dark),
        themeMode: switch (preferences.theme) {
          AppTheme.system => ThemeMode.system,
          AppTheme.light => ThemeMode.light,
          AppTheme.dark => ThemeMode.dark,
        },
        home: HistoryScreen(
          key: historyKey,
          openStore: widget.openStore ?? _openDiary,
          insightStore: widget.insightStore,
          insightDismissalStore:
              widget.insightDismissalStore ??
              (widget.openStore == null
                  ? const SqliteInsightDismissalStore()
                  : null),
        ),
      ),
    );
  }
}

class _RootRouteObserver extends NavigatorObserver {
  _RootRouteObserver(this.onRoot);
  final VoidCallback onRoot;
  Route<dynamic>? current;
  int version = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    current = route;
    version++;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    version++;
    if (current == route) current = previousRoute;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    version++;
    if (current == oldRoute) current = newRoute;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    version++;
    current = previousRoute;
    WidgetsBinding.instance.addPostFrameCallback((_) => onRoot());
  }
}

class _PreferencesScope extends InheritedWidget {
  const _PreferencesScope({required this.state, required super.child});
  final _GoodMoodAppState state;

  static _GoodMoodAppState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PreferencesScope>()?.state;

  @override
  bool updateShouldNotify(_PreferencesScope oldWidget) => true;
}

class _SettingsButton extends StatelessWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context) {
    final state = _PreferencesScope.maybeOf(context);
    if (state == null) {
      return const SizedBox.shrink();
    }
    return IconButton(
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
      ),
      tooltip: AppLocalizations.of(context)!.settings,
      icon: const Icon(Icons.settings_outlined),
      onPressed: () {
        final store = state.historyKey.currentState?.store;
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => _SettingsScreen(
              repository: store is EntryRepository ? store : null,
            ),
          ),
        );
      },
    );
  }
}

class _SettingsScreen extends StatelessWidget {
  const _SettingsScreen({this.root = false, this.repository});
  final bool root;
  final EntryRepository? repository;

  @override
  Widget build(BuildContext context) {
    final state = _PreferencesScope.maybeOf(context)!;
    final l = AppLocalizations.of(context)!;
    final value = state.preferences;
    return PopScope(
      canPop: !state.saving,
      child: Scaffold(
        appBar: AppBar(title: Text(l.settings)),
        body: SafeArea(
          child: state.loading
              ? const Center(child: CircularProgressIndicator())
              : state.readError
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l.preferencesReadError),
                      TextButton(onPressed: state._read, child: Text(l.retry)),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      l.language,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    RadioGroup<AppLanguage>(
                      groupValue: value.language,
                      onChanged: (selected) {
                        if (!state.saving &&
                            selected != null &&
                            selected != value.language) {
                          state._save(
                            AppPreferences(
                              language: selected,
                              theme: value.theme,
                            ),
                          );
                        }
                      },
                      child: Column(
                        children: [
                          for (final option in AppLanguage.values)
                            RadioListTile<AppLanguage>(
                              title: Text(switch (option) {
                                AppLanguage.system => l.system,
                                AppLanguage.russian => l.russian,
                                AppLanguage.english => l.english,
                              }),
                              value: option,
                              enabled: !state.saving,
                            ),
                        ],
                      ),
                    ),
                    Text(
                      l.theme,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    RadioGroup<AppTheme>(
                      groupValue: value.theme,
                      onChanged: (selected) {
                        if (!state.saving &&
                            selected != null &&
                            selected != value.theme) {
                          state._save(
                            AppPreferences(
                              language: value.language,
                              theme: selected,
                            ),
                          );
                        }
                      },
                      child: Column(
                        children: [
                          for (final option in AppTheme.values)
                            RadioListTile<AppTheme>(
                              title: Text(switch (option) {
                                AppTheme.system => l.system,
                                AppTheme.light => l.light,
                                AppTheme.dark => l.dark,
                              }),
                              value: option,
                              enabled: !state.saving,
                            ),
                        ],
                      ),
                    ),
                    if (root && state.remindersEnabled)
                      const ReminderSettings(),
                    if (state.remindersEnabled && repository != null) ...[
                      const Divider(),
                      ListTile(
                        title: Text(l.portabilityData),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: state.saving ? null : () async {
                          final changed = await Navigator.of(context).push<bool>(
                            MaterialPageRoute(
                              builder: (_) => PortabilityScreen(
                                repository: repository!,
                                backupEnabled: root,
                              ),
                            ),
                          );
                          if (changed == true && state.mounted) {
                            await state._read();
                            await state.historyKey.currentState?._reloadData();
                          }
                        },
                      ),
                    ],
                    if (state.saving)
                      const Center(child: CircularProgressIndicator()),
                    if (state.failedWrite != null) ...[
                      Text(l.preferencesWriteError),
                      TextButton(
                        onPressed: () => state._save(state.failedWrite!),
                        child: Text(l.retry),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

ThemeData _diaryTheme(Brightness brightness) {
  final seed = ColorScheme.fromSeed(
    seedColor: const Color(0xff345836),
    brightness: brightness,
  );
  final colors = brightness == Brightness.light
      ? seed.copyWith(
          primary: const Color(0xff345836),
          onPrimary: Colors.white,
          surface: const Color(0xfffdf6f0),
          onSurface: const Color(0xff242423),
          onSurfaceVariant: const Color(0xff535351),
          primaryContainer: const Color(0xffe6e7d3),
          onPrimaryContainer: const Color(0xff203d23),
          surfaceContainerLow: const Color(0xfff6efe3),
          surfaceContainer: const Color(0xfff7efe9),
          outline: const Color(0xff827c74),
          outlineVariant: const Color(0xffe5ddd4),
        )
      : seed;
  final theme = ThemeData(colorScheme: colors);
  return theme.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
      titleSpacing: 8,
      titleTextStyle: theme.textTheme.titleLarge!.copyWith(
        color: colors.onSurface,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: theme.textTheme.labelLarge!.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

String _sleepDuration(AppLocalizations l, int minutes) =>
    l.sleepDuration(minutes ~/ 60, minutes % 60);

String _entryDay(BuildContext context, DateTime date) {
  final l = AppLocalizations.of(context)!;
  final today = DateUtils.dateOnly(DateTime.now());
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final relative = date == today
      ? l.today
      : date == yesterday
      ? l.yesterday
      : null;
  if (relative == null) {
    return MaterialLocalizations.of(context).formatFullDate(date);
  }
  final monthDay = DateFormat.MMMMd(l.localeName).format(date);
  return '$relative, $monthDay';
}

enum _ScoreTone {
  mood(0xffe2e6c6, 0xff213a20, 0xff647a3e, 0xff37472d, 0xffdbe9bd, 0xffafc580),
  energy(
    0xfffddfc2,
    0xff432b16,
    0xffbe7631,
    0xff503820,
    0xffffdfbd,
    0xffe7ad72,
  ),
  focus(0xffebe2f2, 0xff3e2e4e, 0xff8c719e, 0xff493d54, 0xfff0def8, 0xffc8a9d9),
  aggression(
    0xfff2ded6,
    0xff502f27,
    0xffa86d5b,
    0xff543c35,
    0xffffdbcf,
    0xffdba590,
  ),
  sleep(0xffdde7ed, 0xff283d49, 0xff6b8797, 0xff394b55, 0xffd5e8f2, 0xffa4bfce),
  anxiety(
    0xffe2e4d2,
    0xff2c3f2d,
    0xff6d7d66,
    0xff3b4838,
    0xffdee8d5,
    0xffb0c3a6,
  );

  const _ScoreTone(
    this.lightFill,
    this.lightInk,
    this.lightTrack,
    this.darkFill,
    this.darkInk,
    this.darkTrack,
  );

  final int lightFill, lightInk, lightTrack, darkFill, darkInk, darkTrack;

  ({Color fill, Color ink, Color track}) colors(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return (
      fill: Color(dark ? darkFill : lightFill),
      ink: Color(dark ? darkInk : lightInk),
      track: Color(dark ? darkTrack : lightTrack),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.openStore,
    this.insightStore,
    this.insightDismissalStore,
    this.readOnly = false,
  });
  final Future<EntryStore> Function() openStore;
  final InsightStore? insightStore;
  final InsightDismissalStore? insightDismissalStore;
  final bool readOnly;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with WidgetsBindingObserver {
  EntryStore? store;
  final entries = <SavedEntry>[];
  bool loading = true;
  bool error = false;
  bool hasMore = true;
  Timer? cleanupTimer;
  Timer? dayTimer;
  bool cleanupError = false;
  final cleanupVersion = ValueNotifier<int>(0);
  final entryChanges = ValueNotifier<int>(0);
  int dataVersion = 0;
  Future<HistorySummary>? summary;
  int selectedTab = 0;
  SavedInsight? matchedInsight;
  int matchGeneration = 0;
  int tabGeneration = 0;
  DateTime matchDay = DateUtils.dateOnly(DateTime.now());
  bool dismissalError = false;
  bool dismissalBusy = false;
  DateTime? undoDay;
  void _scheduleDayChange() {
    dayTimer?.cancel();
    final now = DateTime.now();
    dayTimer = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        matchDay = DateUtils.dateOnly(DateTime.now());
        _refreshMatch();
        _scheduleDayChange();
      },
    );
  }

  Future<void> _refreshMatch() async {
    final current = store;
    final insights =
        widget.insightStore ??
        (current is InsightStore ? current as InsightStore : null);
    final generation = ++matchGeneration;
    if (mounted) setState(() => matchedInsight = null);
    if (current == null || insights == null || widget.readOnly) return;
    final today = DateUtils.dateOnly(DateTime.now());
    try {
      final hidden =
          await widget.insightDismissalStore?.isHidden(today) ?? false;
      if (!mounted ||
          generation != matchGeneration ||
          today != DateUtils.dateOnly(DateTime.now())) {
        return;
      }
      setState(() => dismissalError = false);
      if (hidden) return;
    } catch (_) {
      if (mounted && generation == matchGeneration) {
        setState(() => dismissalError = true);
      }
      return;
    }
    try {
      final match = await _findMatch(current, insights, today);
      if (mounted &&
          generation == matchGeneration &&
          today == DateUtils.dateOnly(DateTime.now())) {
        setState(() => matchedInsight = match);
      }
    } catch (_) {}
  }

  Future<SavedInsight?> _findMatch(
    EntryStore current,
    InsightStore insights,
    DateTime today,
  ) async {
    if (current is EntryRepository && identical(current, insights)) {
      return current.readMatchingInsight(today);
    }
    final page = await current.readPage();
    final latest =
        page.isNotEmpty && DateUtils.isSameDay(page.first.entry.date, today)
        ? page.first
        : null;
    final label = latest?.entry.stateLabel;
    final period = current is PeriodStore
        ? await (current as PeriodStore).readCurrentPeriod()
        : null;
    final periodLabel =
        period != null &&
            !DateUtils.dateOnly(period.start).isAfter(today) &&
            period.end == null
        ? period.label
        : null;
    SavedInsight? match;
    var bestRank = 0;
    for (final item in await insights.readInsights()) {
      final entryMatch = label != null && item.draft.stateLabel == label;
      final periodMatch =
          periodLabel != null && item.draft.periodLabel == periodLabel;
      final rank = entryMatch && periodMatch
          ? 3
          : periodMatch && item.draft.stateLabel == null
          ? 2
          : entryMatch && item.draft.periodLabel == null
          ? 1
          : 0;
      if (rank == 0 || rank < bestRank) continue;
      if (rank > bestRank ||
          match == null ||
          item.updatedAt.isAfter(match.updatedAt) ||
          (item.updatedAt == match.updatedAt && item.id > match.id)) {
        match = item;
        bestRank = rank;
      }
    }
    return match;
  }

  Future<void> _openReminderInsight(bool Function() routeUnchanged) async {
    final current = store;
    final insights =
        widget.insightStore ??
        (current is InsightStore ? current as InsightStore : null);
    final dismissal = widget.insightDismissalStore;
    if (current == null ||
        insights == null ||
        dismissal == null ||
        widget.readOnly ||
        dismissalBusy) {
      return;
    }
    final today = DateUtils.dateOnly(DateTime.now());
    final generation = matchGeneration;
    final tab = tabGeneration;
    try {
      if (await dismissal.isHidden(today)) return;
      final match = await _findMatch(current, insights, today);
      if (!mounted ||
          match == null ||
          generation != matchGeneration ||
          tab != tabGeneration ||
          selectedTab != 0 ||
          dismissalBusy ||
          today != DateUtils.dateOnly(DateTime.now()) ||
          !routeUnchanged()) {
        return;
      }
      await _openInsight(match);
    } catch (_) {}
  }

  Future<void> _hideInsight() async {
    final dismissal = widget.insightDismissalStore;
    if (dismissal == null || dismissalBusy) return;
    final day = DateUtils.dateOnly(DateTime.now());
    setState(() {
      dismissalBusy = true;
      dismissalError = false;
    });
    try {
      await dismissal.hide(day);
      if (!mounted) return;
      matchGeneration++;
      setState(() => matchedInsight = null);
      if (day != DateUtils.dateOnly(DateTime.now())) {
        _refreshMatch();
        return;
      }
      setState(() => undoDay = day);
    } catch (_) {
      if (mounted) setState(() => dismissalError = true);
    } finally {
      if (mounted) setState(() => dismissalBusy = false);
    }
  }

  Future<void> _undoHide(DateTime day) async {
    final dismissal = widget.insightDismissalStore;
    if (dismissal == null || dismissalBusy) return;
    setState(() {
      dismissalBusy = true;
      dismissalError = false;
    });
    try {
      await dismissal.unhide(day);
      if (mounted) {
        setState(() => undoDay = null);
        _refreshMatch();
      }
    } catch (_) {
      if (mounted) setState(() => dismissalError = true);
    } finally {
      if (mounted) setState(() => dismissalBusy = false);
    }
  }

  Future<void> _openMatchedInsight() async {
    final item = matchedInsight;
    if (item != null) await _openInsight(item);
  }

  Future<void> _openInsight(SavedInsight item) async {
    final current = store;
    final insights =
        widget.insightStore ??
        (current is InsightStore ? current as InsightStore : null);
    if (current == null || insights == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InsightDetail(
          store: insights,
          entries: current,
          entryChanges: entryChanges,
          insight: item,
          trashed: false,
          onChanged: _refreshMatch,
          openEntry: (entry) => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) =>
                  EntryDetail(saved: entry, store: current, onChanged: _open),
            ),
          ),
        ),
      ),
    );
    if (mounted) _refreshMatch();
  }

  void _refreshSummary() {
    if (!mounted || widget.readOnly || store == null) return;
    setState(() {
      summary = store!.readSummary(days: 7, through: DateTime.now());
      summary!.ignore();
    });
  }

  @override
  void initState() {
    super.initState();
    if (!widget.readOnly) {
      WidgetsBinding.instance.addObserver(this);
      _scheduleDayChange();
      cleanupTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        _cleanup();
        final today = DateUtils.dateOnly(DateTime.now());
        if (today != matchDay) {
          matchDay = today;
          _refreshMatch();
        }
      });
    }
    _open();
  }

  Future<void> _reloadData() {
    dataVersion++;
    return _open();
  }

  Future<void> _open() async {
    if (!mounted) return;
    setState(() {
      loading = true;
      error = false;
      matchGeneration++;
      matchedInsight = null;
    });
    try {
      if (store == null) {
        final opened = await widget.openStore();
        if (!mounted) {
          if (!widget.readOnly) await opened.close();
          return;
        }
        store = opened;
      }
      _refreshSummary();
      if (!widget.readOnly) await _cleanup();
      entries.clear();
      final page = await store!.readPage();
      entries.addAll(page);
      hasMore = page.isNotEmpty;
    } catch (_) {
      error = true;
    }
    if (mounted) setState(() => loading = false);
    if (mounted) {
      _refreshMatch();
      _PreferencesScope.maybeOf(context)?._openReminder();
    }
  }

  Future<void> _loadMore() async {
    setState(() {
      loading = true;
      error = false;
    });
    try {
      final page = await store!.readPage(before: entries.last.entry.date);
      entries.addAll(page);
      hasMore = page.isNotEmpty;
    } catch (_) {
      error = true;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _cleanup() async {
    final current = store;
    if (current == null) return;
    try {
      await current.purgeExpiredTrash();
      if (mounted) {
        setState(() {
          cleanupError = false;
          cleanupVersion.value++;
        });
      }
    } catch (_) {
      if (mounted) setState(() => cleanupError = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _cleanup();
      _refreshSummary();
      matchDay = DateUtils.dateOnly(DateTime.now());
      _refreshMatch();
      _scheduleDayChange();
    }
  }

  Future<void> _showTrash() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _TrashScreen(
          store: store!,
          cleanupChanges: cleanupVersion,
          onChanged: _open,
        ),
      ),
    );
  }

  @override
  void dispose() {
    cleanupTimer?.cancel();
    dayTimer?.cancel();
    cleanupVersion.dispose();
    entryChanges.dispose();
    if (!widget.readOnly) WidgetsBinding.instance.removeObserver(this);
    if (!widget.readOnly) store?.close();
    super.dispose();
  }

  Future<void> _newEntry() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/new-entry'),
        builder: (_) => EntryForm(store: store!),
      ),
    );
    if (saved == true && mounted) await _open();
  }

  Widget _feed(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final diaryBackground = light ? const Color(0xfffbf4f0) : colors.surface;
    final diaryInk = light ? const Color(0xff181816) : colors.onSurface;
    final diaryGreen = light ? const Color(0xff28542e) : colors.primary;
    const inset = EdgeInsets.symmetric(horizontal: 16);
    return Scaffold(
      backgroundColor: diaryBackground,
      appBar: widget.readOnly
          ? AppBar(title: Text(l.checkHistory))
          : AppBar(
              toolbarHeight: 0,
              backgroundColor: diaryBackground,
              automaticallyImplyLeading: false,
            ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: inset.add(const EdgeInsets.only(top: 12, bottom: 12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 3, left: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.appTitle,
                                  style: theme.textTheme.titleMedium!.copyWith(
                                    color: diaryGreen,
                                    fontSize: 13,
                                    height: 1.25,
                                    letterSpacing: 0,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Semantics(
                                  header: true,
                                  child: Text(
                                    l.history,
                                    style: theme.textTheme.headlineLarge!
                                        .copyWith(
                                          color: diaryInk,
                                          fontSize: 25,
                                          fontWeight: FontWeight.w800,
                                          height: 1.1,
                                          letterSpacing: 0,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!widget.readOnly) ...[
                          if (store != null)
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: diaryGreen,
                                minimumSize: const Size(48, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                tapTargetSize: MaterialTapTargetSize.padded,
                                visualDensity: VisualDensity.standard,
                              ),
                              onPressed: _showTrash,
                              child: Text(l.trash),
                            ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        l.historySubtitle,
                        style: theme.textTheme.bodyLarge!.copyWith(
                          color: colors.onSurfaceVariant,
                          fontSize: 13,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                    if (cleanupError)
                      Text(
                        l.cleanupError,
                        style: TextStyle(color: colors.error),
                      ),
                    if (!widget.readOnly && !error && store != null) ...[
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: diaryGreen,
                            minimumSize: const Size(160, 27),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            visualDensity: VisualDensity.standard,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                            textStyle: theme.textTheme.labelLarge!.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                          ),
                          onPressed: _newEntry,
                          icon: const Icon(Icons.add, size: 16),
                          label: Text(l.newEntry),
                        ),
                      ),
                      if (store is PeriodStore)
                        CurrentPeriod(
                          store: store as PeriodStore,
                          refresh: entryChanges,
                          onChanged: _refreshMatch,
                        ),
                      if (dismissalError)
                        TextButton(
                          onPressed: _refreshMatch,
                          child: Text(l.insightDismissalError),
                        ),
                      if (undoDay == DateUtils.dateOnly(DateTime.now()))
                        Row(
                          children: [
                            Expanded(child: Text(l.insightHidden)),
                            TextButton(
                              onPressed: dismissalBusy
                                  ? null
                                  : () => _undoHide(undoDay!),
                              child: Text(l.periodUndo),
                            ),
                          ],
                        ),
                      if (matchedInsight != null)
                        Container(
                          margin: const EdgeInsets.only(top: 8, bottom: 8),
                          padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
                          decoration: BoxDecoration(
                            color: light
                                ? const Color(0xffdfe5ce)
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.bookmark_border,
                                    size: 22,
                                    color: diaryInk,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      l.insightFromYours,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            color: diaryInk,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  if (widget.insightDismissalStore != null)
                                    PopupMenuButton<String>(
                                      icon: Icon(
                                        Icons.more_horiz,
                                        color: diaryInk,
                                      ),
                                      enabled: !dismissalBusy,
                                      onSelected: (_) => _hideInsight(),
                                      itemBuilder: (_) => [
                                        PopupMenuItem(
                                          value: 'hide',
                                          child: Text(l.insightHideToday),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                              InkWell(
                                onTap: _openMatchedInsight,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        matchedInsight!.draft.advice.first,
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                              color: diaryInk,
                                              fontSize: 21,
                                              height: 1.08,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        '${l.insightOpen} →',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              color: diaryGreen,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (summary != null)
                        SummaryPreview(
                          store: store!,
                          summary: summary!,
                          retry: _refreshSummary,
                          onReturn: () {
                            entryChanges.value++;
                            _refreshMatch();
                          },
                        ),
                    ],
                  ],
                ),
              ),
            ),
            if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: loading
                      ? const CircularProgressIndicator()
                      : error
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(l.historyError),
                              FilledButton(
                                onPressed: _open,
                                child: Text(l.retry),
                              ),
                            ],
                          ),
                        )
                      : Text(l.empty),
                ),
              )
            else
              SliverPadding(
                padding: inset.add(const EdgeInsets.only(bottom: 12)),
                sliver: SliverList.builder(
                  itemCount: entries.length + 1,
                  itemBuilder: (context, index) {
                    if (index == entries.length) {
                      if (error) {
                        return Column(
                          children: [
                            Text(l.historyError),
                            TextButton(
                              onPressed: _loadMore,
                              child: Text(l.retry),
                            ),
                          ],
                        );
                      }
                      if (loading) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return hasMore
                          ? Center(
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: diaryGreen,
                                  minimumSize: const Size(48, 48),
                                  tapTargetSize: MaterialTapTargetSize.padded,
                                  visualDensity: VisualDensity.standard,
                                  textStyle: theme.textTheme.labelLarge!
                                      .copyWith(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0,
                                      ),
                                ),
                                onPressed: _loadMore,
                                child: Text(l.loadMore),
                              ),
                            )
                          : const SizedBox.shrink();
                    }
                    final saved = entries[index];
                    final date = saved.entry.date;
                    final first =
                        index == 0 || entries[index - 1].entry.date != date;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (first)
                          Padding(
                            padding: EdgeInsets.only(
                              top: index == 0 ? 0 : 10,
                              bottom: 6,
                            ),
                            child: Semantics(
                              header: true,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: light
                                      ? const Color(0xffe3e4d1)
                                      : colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  child: Text(
                                    _entryDay(context, date),
                                    style: theme.textTheme.titleMedium!
                                        .copyWith(
                                          color: light
                                              ? const Color(0xff192616)
                                              : colors.onPrimaryContainer,
                                          fontSize: 12,
                                          height: 1.25,
                                          letterSpacing: 0,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        _HistoryCard(
                          saved: saved,
                          store: store!,
                          readOnly: widget.readOnly,
                          onChanged: _open,
                        ),
                        if (index + 1 < entries.length)
                          const SizedBox(height: 8),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.readOnly) return _feed(context);
    final l = AppLocalizations.of(context)!;
    final currentStore = store;
    final insights =
        widget.insightStore ??
        (currentStore is InsightStore ? currentStore as InsightStore : null);
    return Scaffold(
      body: IndexedStack(
        index: selectedTab,
        children: [
          _feed(context),
          if (currentStore != null && insights != null)
            InsightsScreen(
              key: ValueKey(dataVersion),
              store: insights,
              entries: currentStore,
              entryChanges: entryChanges,
              onChanged: _refreshMatch,
              openEntry: (saved) async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => EntryDetail(
                      saved: saved,
                      store: currentStore,
                      onChanged: _open,
                    ),
                  ),
                );
                if (mounted) entryChanges.value++;
              },
            )
          else
            Scaffold(
              body: Center(
                child: loading
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l.historyError),
                          if (currentStore == null)
                            TextButton(onPressed: _open, child: Text(l.retry)),
                        ],
                      ),
              ),
            ),
          _SettingsScreen(
            root: true,
            repository: currentStore is EntryRepository ? currentStore : null,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: (index) {
          if (_PreferencesScope.maybeOf(context)?.saving != true) {
            tabGeneration++;
            setState(() => selectedTab = index);
            if (index == 0) _refreshMatch();
          }
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.view_agenda_outlined),
            label: l.feedTitle,
          ),
          NavigationDestination(
            icon: const Icon(Icons.lightbulb_outline),
            label: l.insightsTitle,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            label: l.settings,
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.saved,
    required this.store,
    required this.readOnly,
    this.onChanged,
  });

  final SavedEntry saved;
  final EntryStore store;
  final bool readOnly;

  /// Refreshes history after a confirmed change or an unconfirmed outcome.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entry = saved.entry;
    final created = saved.createdAt?.toLocal();
    final time = created == null
        ? null
        : material.formatTimeOfDay(
            TimeOfDay.fromDateTime(created),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          );
    final creationDate = created == null
        ? '${saved.historicalCreatedAt ?? '—'} ?'
        : DateUtils.isSameDay(created, entry.date)
            ? time!
            : '${material.formatShortDate(created)} $time';
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(9),
      side: BorderSide(
        color: theme.brightness == Brightness.light
            ? const Color(0xffe0d8d1)
            : colors.outlineVariant,
      ),
    );
    return Material(
      color: theme.brightness == Brightness.light
          ? const Color(0xfffbf4f0)
          : colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EntryDetail(
              saved: saved,
              store: store,
              readOnly: readOnly,
              onChanged: onChanged,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 6, 9, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${l.added}: $creationDate',
                style: theme.textTheme.titleSmall!.copyWith(
                  fontSize: 11,
                  height: 1.3,
                  letterSpacing: 0,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final (label, value, tone) in [
                    (l.mood, entry.mood.toString(), _ScoreTone.mood),
                    (l.energy, entry.energy?.toString() ?? '—', _ScoreTone.energy),
                    (l.anxiety, entry.anxiety?.toString() ?? '—', _ScoreTone.anxiety),
                    if (entry.focus != null)
                      (l.focus, entry.focus.toString(), _ScoreTone.focus),
                    if (entry.aggression != null)
                      (
                        l.aggression,
                        entry.aggression.toString(),
                        _ScoreTone.aggression,
                      ),
                    if (entry.sleepMinutes != null)
                      (
                        l.sleep,
                        _sleepDuration(l, entry.sleepMinutes!),
                        _ScoreTone.sleep,
                      ),
                  ])
                    _ScorePill(label: label, value: value, tone: tone),
                ],
              ),
              if (entry.note != null) ...[
                const SizedBox(height: 5),
                Text(
                  entry.note!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ScorePill extends StatelessWidget {
  const _ScorePill({required this.label, required this.tone, this.value});

  final String label;
  final _ScoreTone tone;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final colors = tone.colors(context);
    final textTheme = Theme.of(context).textTheme;
    final style = value == null
        ? textTheme.titleMedium!.copyWith(height: 1.15)
        : textTheme.bodySmall!.copyWith(
            fontSize: 10,
            height: 1.15,
            letterSpacing: 0,
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(value == null ? 9 : 7),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: value == null ? 11 : 7,
          vertical: 3,
        ),
        child: Text.rich(
          TextSpan(
            text: label,
            children: [
              if (value != null)
                TextSpan(
                  text: '  $value',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          semanticsLabel: value == null ? label : '$label: $value',
          style: style.copyWith(color: colors.ink, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _FormScoreTrackShape extends RectangularSliderTrackShape {
  const _FormScoreTrackShape();

  // Поднимаем шкалу внутри неизменной области касания высотой 48 dp.
  static const lift = 16.0;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) => super.getPreferredRect(
    parentBox: parentBox,
    offset: offset - const Offset(0, lift),
    sliderTheme: sliderTheme,
    isEnabled: isEnabled,
    isDiscrete: isDiscrete,
  );
}

class _FormScoreTickMarkShape extends SliderTickMarkShape {
  const _FormScoreTickMarkShape(this.color);

  final Color color;
  static const _size = Size(1.25, 12);

  @override
  Size getPreferredSize({
    required SliderThemeData sliderTheme,
    required bool isEnabled,
  }) => _size;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    required bool isEnabled,
    required TextDirection textDirection,
  }) {
    context.canvas.drawRect(
      Rect.fromCenter(center: center, width: _size.width, height: _size.height),
      Paint()..color = color,
    );
  }
}

class _FormScoreThumbShape extends RoundSliderThumbShape {
  const _FormScoreThumbShape(this.outline)
    : super(enabledThumbRadius: 8, elevation: 0, pressedElevation: 0);

  final Color outline;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    if (sliderTheme.thumbColor != Colors.transparent) {
      context.canvas.drawCircle(
        center,
        enabledThumbRadius + 2,
        Paint()..color = outline,
      );
    }
    super.paint(
      context,
      center,
      activationAnimation: activationAnimation,
      enableAnimation: enableAnimation,
      isDiscrete: isDiscrete,
      labelPainter: labelPainter,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      textDirection: textDirection,
      value: value,
      textScaleFactor: textScaleFactor,
      sizeWithOverflow: sizeWithOverflow,
    );
  }
}

class EntryForm extends StatefulWidget {
  const EntryForm({super.key, required this.store, this.initial});
  final EntryStore store;

  /// Заполненная запись для правки; null — создание новой.
  final SavedEntry? initial;
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  final formKey = GlobalKey<FormState>();
  final mood = TextEditingController();
  final energy = TextEditingController();
  final anxiety = TextEditingController();
  final focus = TextEditingController();
  final aggression = TextEditingController();
  final hours = TextEditingController();
  final minutes = TextEditingController();
  final note = TextEditingController();
  final scorePointers = <int, TextEditingController>{};
  final startingScores = <TextEditingController>{};
  DateTime date = DateUtils.dateOnly(DateTime.now());
  StateLabel? stateLabel;
  bool dirty = false;
  bool sleepChanged = false;
  bool saving = false;
  bool saveError = false;
  bool saveUnknown = false;
  bool leaving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial == null) return;
    final entry = initial.entry;
    date = entry.date;
    stateLabel = entry.stateLabel;
    mood.text = '${entry.mood}';
    energy.text = entry.energy?.toString() ?? '';
    anxiety.text = entry.anxiety?.toString() ?? '';
    focus.text = entry.focus?.toString() ?? '';
    aggression.text = entry.aggression?.toString() ?? '';
    final sleep = entry.sleepMinutes;
    if (sleep != null) {
      hours.text = '${sleep ~/ 60}';
      minutes.text = '${sleep % 60}';
    }
    note.text = entry.note ?? '';
  }

  @override
  void dispose() {
    for (final controller in [
      mood,
      energy,
      anxiety,
      focus,
      aggression,
      hours,
      minutes,
      note,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _exit() async {
    if (saving) return;
    if (!dirty) {
      setState(() => leaving = true);
      Navigator.of(context).pop(saveUnknown);
      return;
    }
    final l = AppLocalizations.of(context)!;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.discardTitle),
        content: Text(l.discardMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.keepEditing),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.discard),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => leaving = true);
      Navigator.of(context).pop(saveUnknown);
    }
  }

  Future<void> _save() async {
    if (saving || saveUnknown) return;
    if (!formKey.currentState!.validate()) return;
    if (date.isAfter(DateUtils.dateOnly(DateTime.now()))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.futureDate)),
      );
      return;
    }
    setState(() {
      saving = true;
      saveError = false;
    });
    final hasSleep = hours.text.isNotEmpty || minutes.text.isNotEmpty;
    final entry = Entry(
      date: date,
      mood: int.parse(mood.text),
      energy: int.tryParse(energy.text),
      anxiety: int.tryParse(anxiety.text),
      focus: int.tryParse(focus.text),
      aggression: int.tryParse(aggression.text),
      sleepMinutes: hasSleep
          ? (int.tryParse(hours.text) ?? 0) * 60 +
                (int.tryParse(minutes.text) ?? 0)
          : null,
      note: note.text.isEmpty ? null : note.text,
      stateLabel: stateLabel,
    );
    final initial = widget.initial;
    try {
      if (initial == null) {
        await widget.store.create(entry);
      } else {
        await widget.store.update(initial, entry);
      }
    } on EntryWriteRolledBack catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          saveError = true;
        });
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          saveUnknown = true;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => leaving = true);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final material = MaterialLocalizations.of(context);
    Widget score(
      String label,
      TextEditingController controller,
      _ScoreTone tone, {
      bool required = false,
    }) {
      final shades = tone.colors(context);
      final number = int.tryParse(controller.text);
      final selected = number != null && number >= 0 && number <= 10;
      final fieldLabel = '$label (0–10)';
      final inactiveTrack = colors.onSurfaceVariant.withValues(alpha: 0.33);
      return FormField<String>(
        validator: (_) {
          if (controller.text.isEmpty) return required ? l.requiredScore : null;
          final score = int.tryParse(controller.text);
          if (score != null && score >= 0 && score <= 10) return null;
          return required ? l.requiredScore : l.optionalScore;
        },
        builder: (field) {
          void select(double value) {
            final text = value.round().toString();
            if (controller.text == text) return;
            setState(() {
              controller.text = text;
              dirty = true;
            });
            field.didChange(controller.text);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _ScorePill(label: label, tone: tone),
                    ),
                  ),
                  if (!required && controller.text.isNotEmpty)
                    IconButton(
                      tooltip: material.clearButtonTooltip,
                      onPressed: saving
                          ? null
                          : () {
                              setState(() {
                                controller.clear();
                                dirty = true;
                              });
                              field.didChange('');
                            },
                      icon: const Icon(Icons.clear),
                    ),
                  Semantics(
                    label: fieldLabel,
                    child: SizedBox(
                      width: 48,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: shades.fill,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const SizedBox(width: 39, height: 28),
                          ),
                          TextFormField(
                            key: ValueKey(fieldLabel),
                            controller: controller,
                            enabled: !saving,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: shades.ink,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                            decoration: InputDecoration(
                              hintText: '—',
                              hintStyle: TextStyle(color: shades.ink),
                              isDense: true,
                              constraints: const BoxConstraints(minHeight: 48),
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 8,
                              ),
                              border: InputBorder.none,
                              focusedBorder: OutlineInputBorder(
                                borderSide: BorderSide(color: colors.primary),
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            onChanged: (value) {
                              setState(() => dirty = true);
                              field.didChange(value);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                height: 48,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 3,
                        trackShape: const _FormScoreTrackShape(),
                        tickMarkShape: _FormScoreTickMarkShape(colors.outline),
                        thumbShape: _FormScoreThumbShape(
                          theme.brightness == Brightness.light
                              ? colors.onPrimary
                              : colors.surface,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                        activeTrackColor: selected
                            ? shades.track
                            : inactiveTrack,
                        inactiveTrackColor: inactiveTrack,
                        thumbColor: selected
                            ? shades.track
                            : Colors.transparent,
                      ),
                      child: Listener(
                        onPointerDown: (event) {
                          scorePointers[event.pointer] = controller;
                        },
                        onPointerUp: (event) {
                          scorePointers.remove(event.pointer);
                        },
                        onPointerCancel: (event) {
                          // При отмене держим указатель до вызова Slider.
                          Future.microtask(
                            () => scorePointers.remove(event.pointer),
                          );
                        },
                        child: Slider(
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          value: selected ? number.toDouble() : 5,
                          min: 0,
                          max: 10,
                          divisions: 10,
                          label: label,
                          showValueIndicator: ShowValueIndicator.never,
                          semanticFormatterCallback: (value) =>
                              !selected && value == 5
                              ? l.scoreUnset
                              : value.round().toString(),
                          onChangeStart: saving
                              ? null
                              : (_) {
                                  if (!scorePointers.containsValue(
                                    controller,
                                  )) {
                                    return;
                                  }
                                  // Первый onChanged может прийти до победы жеста.
                                  startingScores.add(controller);
                                  Future.microtask(
                                    () => startingScores.remove(controller),
                                  );
                                },
                          onChanged: saving
                              ? null
                              : (value) {
                                  if (!startingScores.contains(controller)) {
                                    select(value);
                                  }
                                },
                          onChangeEnd: saving
                              ? null
                              : (value) {
                                  // Slider завершает и отменённый жест до отпускания.
                                  if (!scorePointers.containsValue(
                                    controller,
                                  )) {
                                    select(value);
                                  }
                                },
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              4,
                              0,
                              4,
                              _FormScoreTrackShape.lift,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var i = 0; i <= 10; i++)
                                  SizedBox(
                                    width: 22,
                                    child: Text(
                                      '$i',
                                      textAlign: TextAlign.center,
                                      textScaler: MediaQuery.textScalerOf(
                                        context,
                                      ).clamp(maxScaleFactor: 1.3),
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (field.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      field.errorText!,
                      style: theme.textTheme.bodySmall!.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    String? validateSleep(String? _) {
      if (!sleepChanged && widget.initial != null) return null;
      final h = hours.text.isEmpty ? 0 : int.tryParse(hours.text);
      final m = minutes.text.isEmpty ? 0 : int.tryParse(minutes.text);
      if (h == null || m == null || h > 24 || m > 59 || h * 60 + m > 1440) {
        return l.invalidSleep;
      }
      return null;
    }

    return PopScope(
      canPop: leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.initial == null ? l.newEntry : l.editEntry),
          actions: const [_SettingsButton()],
        ),
        body: SafeArea(
          top: false,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: colors.onPrimaryContainer,
                        backgroundColor: colors.primaryContainer,
                        minimumSize: const Size(48, 28),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        textStyle: theme.textTheme.labelLarge!.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: saving
                          ? null
                          : () async {
                              final today = DateUtils.dateOnly(DateTime.now());
                              final selected = await showDatePicker(
                                context: context,
                                initialDate: date.isAfter(today) ? today : date,
                                firstDate: DateTime(1),
                                lastDate: today,
                              );
                              if (selected != null && mounted) {
                                setState(() {
                                  date = selected;
                                  dirty = true;
                                });
                              }
                            },
                      icon: const Icon(Icons.calendar_today, size: 17),
                      label: Text(
                        _entryDay(context, date),
                        semanticsLabel:
                            '${l.date}: ${_entryDay(context, date)}',
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Semantics(
                    header: true,
                    child: Text(
                      l.formTitle,
                      style: theme.textTheme.headlineMedium!.copyWith(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    l.formSubtitle,
                    style: theme.textTheme.bodyLarge!.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  score(l.mood, mood, _ScoreTone.mood, required: true),
                  score(l.energy, energy, _ScoreTone.energy,
                      required: widget.initial == null || widget.initial!.entry.energy != null),
                  score(l.anxiety, anxiety, _ScoreTone.anxiety,
                      required: widget.initial == null || widget.initial!.entry.anxiety != null),
                  const SizedBox(height: 5),
                  score(l.focus, focus, _ScoreTone.focus),
                  score(l.aggression, aggression, _ScoreTone.aggression),
                  StateLabelField(
                    value: stateLabel,
                    onChanged: (value) => setState(() {
                      stateLabel = value;
                      dirty = true;
                    }),
                  ),
                  const SizedBox(height: 10),
                  Text(l.sleep, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: hours,
                          enabled: !saving,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (_) {
                            dirty = true;
                            sleepChanged = true;
                          },
                          decoration: InputDecoration(
                            labelText: l.hours,
                            border: const OutlineInputBorder(),
                          ),
                          validator: validateSleep,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: minutes,
                          enabled: !saving,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (_) {
                            dirty = true;
                            sleepChanged = true;
                          },
                          decoration: InputDecoration(
                            labelText: l.minutes,
                            border: const OutlineInputBorder(),
                          ),
                          validator: validateSleep,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    l.note,
                    style: theme.textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Semantics(
                    label: l.note,
                    child: TextFormField(
                      key: ValueKey(l.note),
                      controller: note,
                      enabled: !saving,
                      minLines: 2,
                      maxLines: null,
                      style: theme.textTheme.bodyLarge!.copyWith(height: 1.1),
                      keyboardType: TextInputType.multiline,
                      onChanged: (_) => dirty = true,
                      decoration: InputDecoration(
                        hintText: l.noteHint,
                        hintStyle: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                        filled: true,
                        fillColor: colors.surfaceContainer,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                          borderSide: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                    ),
                  ),
                  if (saveError)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        l.saveError,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  if (saveUnknown) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        l.saveUnknown,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => HistoryScreen(
                            openStore: () async => widget.store,
                            readOnly: true,
                          ),
                        ),
                      ),
                      child: Text(l.checkHistory),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: saving || saveUnknown ? null : _save,
                    child: Text(
                      widget.initial == null ? l.save : l.saveChanges,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EntryDetail extends StatefulWidget {
  const EntryDetail({
    super.key,
    required this.saved,
    required this.store,
    this.readOnly = false,
    this.onChanged,
  });
  final SavedEntry saved;
  final EntryStore store;
  final bool readOnly;
  final VoidCallback? onChanged;
  @override
  State<EntryDetail> createState() => _EntryDetailState();
}

class _EntryDetailState extends State<EntryDetail> {
  late SavedEntry saved = widget.saved;
  bool deleting = false;

  Future<void> _delete() async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.deleteTitle),
        content: Text(l.deleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.moveToTrash),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => deleting = true);
    try {
      await widget.store.moveToTrash(saved.id);
      if (!mounted) return;
      widget.onChanged?.call();
      Navigator.of(context).pop();
    } catch (_) {
      widget.onChanged?.call();
      SavedEntry? fresh;
      try {
        fresh = await widget.store.readById(saved.id);
      } catch (_) {
        // The outcome remains unconfirmed; leave the detail screen.
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.mutationError)));
      if (fresh == null) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          saved = fresh!;
          deleting = false;
        });
      }
    }
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EntryForm(store: widget.store, initial: saved),
      ),
    );
    if (changed != true || !mounted) return;
    widget.onChanged?.call();
    SavedEntry? fresh;
    try {
      fresh = await widget.store.readById(saved.id);
    } catch (_) {
      // Reloaded history is the source of truth if this entry cannot be read.
    }
    if (!mounted) return;
    if (fresh == null) {
      final l = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.mutationError)));
      Navigator.of(context).pop();
      return;
    }
    setState(() => saved = fresh!);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final entry = saved.entry;
    final created = saved.createdAt?.toLocal();
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text('$label: $value'),
    );
    return PopScope(
      canPop: !deleting,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.detail),
          actions: [
            if (!widget.readOnly)
              Tooltip(
                message: l.editEntry,
                child: Semantics(
                  button: true,
                  label: l.editEntry,
                  child: ExcludeSemantics(
                    child: TextButton(
                      onPressed: deleting ? null : _edit,
                      child: Text(l.edit),
                    ),
                  ),
                ),
              ),
            if (!widget.readOnly)
              IconButton(
                tooltip: l.moveToTrash,
                style: IconButton.styleFrom(minimumSize: const Size.square(48)),
                onPressed: deleting ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            line(l.date, material.formatFullDate(entry.date)),
            line(
              l.added,
              created == null
                  ? '${saved.historicalCreatedAt ?? '—'} ?'
                  : '${material.formatFullDate(created)} ${material.formatTimeOfDay(TimeOfDay.fromDateTime(created))}',
            ),
            line(l.mood, '${entry.mood}'),
            line(l.energy, entry.energy?.toString() ?? '—'),
            line(l.anxiety, entry.anxiety?.toString() ?? '—'),
            line(l.focus, entry.focus?.toString() ?? '—'),
            line(l.aggression, entry.aggression?.toString() ?? '—'),
            line(
              l.sleep,
              entry.sleepMinutes == null
                  ? '—'
                  : _sleepDuration(l, entry.sleepMinutes!),
            ),
            Text(l.note, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(entry.note ?? '—', softWrap: true),
          ],
        ),
      ),
    );
  }
}

class _TrashScreen extends StatefulWidget {
  const _TrashScreen({
    required this.store,
    required this.cleanupChanges,
    required this.onChanged,
  });
  final EntryStore store;
  final ValueNotifier<int> cleanupChanges;
  final Future<void> Function() onChanged;

  @override
  State<_TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<_TrashScreen> {
  List<SavedEntry> entries = [];
  bool loading = true;
  bool error = false;
  bool restoring = false;
  int request = 0;

  @override
  void initState() {
    super.initState();
    widget.cleanupChanges.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.cleanupChanges.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final current = ++request;
    if (mounted) {
      setState(() {
        loading = true;
        error = false;
      });
    }
    try {
      final result = await widget.store.readTrash();
      if (mounted && current == request) {
        setState(() {
          entries = result;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted && current == request) {
        setState(() {
          error = true;
          loading = false;
        });
      }
    }
  }

  Future<void> _restore(SavedEntry saved) async {
    setState(() => restoring = true);
    var failed = false;
    try {
      await widget.store.restoreFromTrash(saved.id);
    } catch (_) {
      failed = true;
    }
    await widget.onChanged();
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    setState(() => restoring = false);
    if (failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.mutationError)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return PopScope(
      canPop: !restoring,
      child: Scaffold(
        appBar: AppBar(title: Text(l.trash)),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : error
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l.trashError),
                    TextButton(onPressed: _load, child: Text(l.retry)),
                  ],
                ),
              )
            : entries.isEmpty
            ? Center(child: Text(l.trashEmpty))
            : ListView.builder(
                itemCount: entries.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Text(
                        l.trashCount(entries.length),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    );
                  }
                  final saved = entries[index - 1];
                  return ListTile(
                    title: Text(_entryDay(context, saved.entry.date)),
                    subtitle: Text(
                      saved.entry.note ?? '${l.mood}: ${saved.entry.mood}',
                    ),
                    trailing: TextButton(
                      onPressed: restoring ? null : () => _restore(saved),
                      child: Text(l.restore),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
