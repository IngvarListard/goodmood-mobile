import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import 'activities/activity.dart';
import 'activities/activity_catalog_screen.dart';
import 'activities/activity_picker.dart';
import 'activities/activity_presentation.dart';
import 'entries/entry.dart';
import 'entries/entry_repository.dart';
import 'entries/history_summary.dart';
import 'entries/summary_screen.dart';
import 'insights/insight_carousel.dart';
import 'insights/insight_detail_screen.dart';
import 'insights/insight_dismissal.dart';
import 'insights/insight_form_screen.dart';
import 'insights/insight_matching.dart';
import 'insights/insight_matches_screen.dart';
import 'insights/insight_repository.dart';
import 'insights/insight_ui.dart';
import 'insights/insights_screen.dart';
import 'l10n/app_localizations.dart';
import 'preferences/preferences_store.dart';
import 'portability/portability_screen.dart';
import 'reminders/reminder_channel.dart';
import 'reminders/reminder_settings.dart';
import 'scales/diary_scale.dart';
import 'scales/diary_scale_presentation.dart';
import 'scales/diary_scales_screen.dart';

void main() => runApp(const GoodMoodApp());

class GoodMoodApp extends StatefulWidget {
  const GoodMoodApp({
    super.key,
    this.openStore,
    this.insightStore,
    this.insightDismissalStore,
    this.preferencesStore,
    this.dayReviewScalePreferenceStore,
    this.now,
    this.reminderLaunches,
  });

  final Future<EntryStore> Function()? openStore;
  final InsightStore? insightStore;
  final InsightDismissalStore? insightDismissalStore;
  final PreferencesStore? preferencesStore;
  final DayReviewScalePreferenceStore? dayReviewScalePreferenceStore;

  /// Источник текущего времени для тестов; null — системные часы.
  final DateTime Function()? now;

  /// Тестовый вход напоминаний; в Android его заменяет канал.
  final Stream<String>? reminderLaunches;

  @override
  State<GoodMoodApp> createState() => _GoodMoodAppState();
}

class _GoodMoodAppState extends State<GoodMoodApp> {
  late final PreferencesStore? store =
      widget.preferencesStore ??
      (widget.openStore == null ? const SqlitePreferencesStore() : null);
  late final DayReviewScalePreferenceStore? dayReviewScalePreferenceStore =
      widget.dayReviewScalePreferenceStore ??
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
  StreamSubscription<String>? _reminderSubscription;
  bool get remindersEnabled =>
      !kIsWeb &&
      widget.openStore == null &&
      defaultTargetPlatform == TargetPlatform.android;

  Future<void> _takeReminder() async {
    try {
      final launch = await takeReminderLaunch();
      if (launch != null) _deliverReminder(launch);
    } catch (_) {}
  }

  void _deliverReminder(String launch) {
    if (!mounted) return;
    reminderGeneration++;
    pendingReminder = launch;
    _openReminder();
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
    } else {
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
    _reminderSubscription = widget.reminderLaunches?.listen(_deliverReminder);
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
    _reminderSubscription?.cancel();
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
          insightDismissalStore: widget.insightDismissalStore,
          dayReviewScalePreferenceStore: dayReviewScalePreferenceStore,
          now: widget.now,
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
  const _SettingsButton({required this.onScalesChanged});
  final Future<void> Function() onScalesChanged;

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
      onPressed: () async {
        final history = state.historyKey.currentState;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => _SettingsScreen(
              store: history?.store,
              onScalesChanged: onScalesChanged,
            ),
          ),
        );
      },
    );
  }
}

class _SettingsScreen extends StatelessWidget {
  const _SettingsScreen({this.root = false, this.store, this.onScalesChanged});
  final bool root;
  final EntryStore? store;
  final Future<void> Function()? onScalesChanged;

  @override
  Widget build(BuildContext context) {
    final state = _PreferencesScope.maybeOf(context)!;
    final l = AppLocalizations.of(context)!;
    final value = state.preferences;
    final current = store;
    final repository = current is EntryRepository ? current : null;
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
                    if (root && state.remindersEnabled)
                      ListTile(
                        key: const ValueKey('settings-notifications'),
                        title: Text(l.notifications),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: state.saving
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const ReminderSettingsScreen(),
                                ),
                              ),
                      ),
                    if (root) ...[
                      SwitchListTile(
                        key: const ValueKey('settings-insights-enabled'),
                        title: Text(l.automaticInsights),
                        subtitle: Text(l.automaticInsightsDescription),
                        value: value.insightsEnabled,
                        onChanged: state.saving
                            ? null
                            : (enabled) => state._save(
                                AppPreferences(
                                  language: value.language,
                                  theme: value.theme,
                                  insightsEnabled: enabled,
                                ),
                              ),
                      ),
                      if (state.failedWrite case final failed?
                          when failed.insightsEnabled !=
                              value.insightsEnabled) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            l.preferencesWriteError,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: state.saving
                                ? null
                                : () => state._save(state.failedWrite!),
                            child: Text(l.retry),
                          ),
                        ),
                      ],
                      const Divider(),
                    ],
                    ListTile(
                      key: const ValueKey('settings-language'),
                      title: Text(l.language),
                      subtitle: Text(_languageLabel(l, value.language)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: state.saving
                          ? null
                          : () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => const _LanguageSettingsScreen(),
                              ),
                            ),
                    ),
                    ListTile(
                      key: const ValueKey('settings-theme'),
                      title: Text(l.theme),
                      subtitle: Text(_themeLabel(l, value.theme)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: state.saving
                          ? null
                          : () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => const _ThemeSettingsScreen(),
                              ),
                            ),
                    ),
                    if (current != null) ...[
                      const Divider(),
                      ListTile(
                        key: const ValueKey('settings-diary-scales'),
                        title: Text(l.scaleCatalogTitle),
                        subtitle: Text(l.scaleCatalogSubtitle),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: state.saving
                            ? null
                            : () async {
                                final changed = await Navigator.of(context)
                                    .push<bool>(
                                      MaterialPageRoute(
                                        builder: (_) => DiaryScalesScreen(
                                          catalog: current.scaleCatalog,
                                        ),
                                      ),
                                    );
                                if (changed != true || !state.mounted) return;
                                await Future.wait([
                                  if (state.historyKey.currentState
                                      case final history?)
                                    history._reloadScales(),
                                  if (onScalesChanged case final refresh?)
                                    refresh(),
                                ]);
                              },
                      ),
                    ],
                    if (repository != null) ...[
                      const Divider(),
                      ListTile(
                        title: Text(l.activityTitle),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: state.saving
                            ? null
                            : () async {
                                final changed = await Navigator.of(context)
                                    .push<bool>(
                                      MaterialPageRoute(
                                        builder: (_) => ActivityCatalogScreen(
                                          catalog: repository.activityCatalog,
                                        ),
                                      ),
                                    );
                                if (changed == true && state.mounted) {
                                  await state.historyKey.currentState
                                      ?._reloadData();
                                }
                              },
                      ),
                    ],
                    if (state.remindersEnabled && repository != null) ...[
                      const Divider(),
                      ListTile(
                        title: Text(l.portabilityData),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: state.saving
                            ? null
                            : () async {
                                final changed = await Navigator.of(context)
                                    .push<bool>(
                                      MaterialPageRoute(
                                        builder: (_) => PortabilityScreen(
                                          repository: repository,
                                          backupEnabled: root,
                                        ),
                                      ),
                                    );
                                if (changed == true && state.mounted) {
                                  await state._read();
                                  await state.historyKey.currentState
                                      ?._reloadData();
                                }
                              },
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

String _languageLabel(AppLocalizations l, AppLanguage option) =>
    switch (option) {
      AppLanguage.system => l.system,
      AppLanguage.russian => l.russian,
      AppLanguage.english => l.english,
    };

String _themeLabel(AppLocalizations l, AppTheme option) => switch (option) {
  AppTheme.system => l.system,
  AppTheme.light => l.light,
  AppTheme.dark => l.dark,
};

class _LanguageSettingsScreen extends StatelessWidget {
  const _LanguageSettingsScreen();

  @override
  Widget build(BuildContext context) {
    final state = _PreferencesScope.maybeOf(context)!;
    final l = AppLocalizations.of(context)!;
    final value = state.preferences;
    final failed = state.failedWrite;
    return _PreferenceChoiceScreen<AppLanguage>(
      title: l.language,
      groupValue: value.language,
      options: AppLanguage.values,
      labelBuilder: (option) => _languageLabel(l, option),
      onChanged: (selected) {
        if (!state.saving && selected != null && selected != value.language) {
          state._save(
            AppPreferences(
              language: selected,
              theme: value.theme,
              insightsEnabled: value.insightsEnabled,
            ),
          );
        }
      },
      failedWrite: failed != null && failed.language != value.language
          ? failed
          : null,
      onRetry: () {
        final pending = state.failedWrite;
        if (pending != null) state._save(pending);
      },
    );
  }
}

class _ThemeSettingsScreen extends StatelessWidget {
  const _ThemeSettingsScreen();

  @override
  Widget build(BuildContext context) {
    final state = _PreferencesScope.maybeOf(context)!;
    final l = AppLocalizations.of(context)!;
    final value = state.preferences;
    final failed = state.failedWrite;
    return _PreferenceChoiceScreen<AppTheme>(
      title: l.theme,
      groupValue: value.theme,
      options: AppTheme.values,
      labelBuilder: (option) => _themeLabel(l, option),
      onChanged: (selected) {
        if (!state.saving && selected != null && selected != value.theme) {
          state._save(
            AppPreferences(
              language: value.language,
              theme: selected,
              insightsEnabled: value.insightsEnabled,
            ),
          );
        }
      },
      failedWrite: failed != null && failed.theme != value.theme
          ? failed
          : null,
      onRetry: () {
        final pending = state.failedWrite;
        if (pending != null) state._save(pending);
      },
    );
  }
}

class _PreferenceChoiceScreen<T> extends StatelessWidget {
  const _PreferenceChoiceScreen({
    required this.title,
    required this.groupValue,
    required this.options,
    required this.labelBuilder,
    required this.onChanged,
    required this.failedWrite,
    required this.onRetry,
  });

  final String title;
  final T groupValue;
  final List<T> options;
  final String Function(T) labelBuilder;
  final ValueChanged<T?> onChanged;
  final AppPreferences? failedWrite;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final state = _PreferencesScope.maybeOf(context)!;
    final l = AppLocalizations.of(context)!;
    return PopScope(
      canPop: !state.saving,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              RadioGroup<T>(
                groupValue: groupValue,
                onChanged: onChanged,
                child: Column(
                  children: [
                    for (final option in options)
                      RadioListTile<T>(
                        title: Text(labelBuilder(option)),
                        value: option,
                        enabled: !state.saving,
                      ),
                  ],
                ),
              ),
              if (state.saving)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (failedWrite != null) ...[
                Text(l.preferencesWriteError),
                TextButton(
                  onPressed: state.saving ? null : onRetry,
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

({Color fill, Color ink, Color track}) _scoreColors(
  BuildContext context,
  int value,
) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final dark = theme.brightness == Brightness.dark;
  final pigment = Color(value);
  return (
    fill: Color.alphaBlend(
      pigment.withValues(alpha: dark ? 0.32 : 0.17),
      colors.surface,
    ),
    ink: colors.onSurface,
    track: dark ? Color.lerp(pigment, colors.onSurface, 0.50)! : pigment,
  );
}

class _ScaleReadError extends StatelessWidget {
  const _ScaleReadError({required this.retry});

  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(liveRegion: true, child: Text(l.scaleReadError)),
        TextButton(onPressed: retry, child: Text(l.retry)),
      ],
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.openStore,
    this.insightStore,
    this.insightDismissalStore,
    this.dayReviewScalePreferenceStore,
    this.readOnly = false,
    this.now,
  });
  final Future<EntryStore> Function() openStore;
  final InsightStore? insightStore;
  final InsightDismissalStore? insightDismissalStore;
  final DayReviewScalePreferenceStore? dayReviewScalePreferenceStore;
  final bool readOnly;
  final DateTime Function()? now;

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
  bool paging = false;
  bool pagingFailed = false;
  int requestGeneration = 0;
  final scrollController = ScrollController();
  Timer? cleanupTimer;
  Timer? dayTimer;
  bool cleanupError = false;
  final cleanupVersion = ValueNotifier<int>(0);
  final entryChanges = ValueNotifier<int>(0);
  Future<HistorySummary>? summary;
  List<DiaryScale> scales = const [];
  bool scaleReadError = false;
  int scaleRequest = 0;
  int selectedTab = 0;
  int tabGeneration = 0;
  InsightMatches? matches;
  bool matchError = false;
  int matchGeneration = 0;
  Timer? matchExpiryTimer;
  bool dismissalBusy = false;
  bool createMenuOpen = false;
  Future<void>? createMenuFuture;
  bool showBackToTop = false;
  final libraryKey = GlobalKey<InsightsScreenState>();
  final navBarKey = GlobalKey();
  DateTime _now() => (widget.now ?? DateTime.now)();
  DateTime get _today => DateUtils.dateOnly(_now());
  InsightDismissalStore? get _dismissalStore =>
      widget.insightDismissalStore ??
      (store is InsightDismissalStore ? store as InsightDismissalStore : null);
  InsightStore? get _insightStore {
    final current = store;
    return widget.insightStore ??
        (current is InsightStore ? current as InsightStore : null);
  }

  InsightMatchService? get _matchService {
    final current = store;
    final insights = _insightStore;
    final dismissal = _dismissalStore;
    if (current == null || insights == null || dismissal == null) return null;
    return InsightMatchService(
      insights: insights,
      entries: current,
      dismissals: dismissal,
      clock: _now,
    );
  }

  void _scheduleDayChange() {
    dayTimer?.cancel();
    final now = _now();
    dayTimer = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        if (!mounted) return;
        _refreshMatch();
        _scheduleDayChange();
      },
    );
  }

  void _scheduleMatchExpiry(InsightMatches result) {
    matchExpiryTimer?.cancel();
    final expires = result.expiresAt;
    if (expires == null) return;
    final delay = expires.difference(_now());
    if (delay <= Duration.zero) return;
    matchExpiryTimer = Timer(delay, () {
      if (mounted) _refreshMatch();
    });
  }

  Future<void> _refreshMatch() async {
    final service = _matchService;
    final generation = ++matchGeneration;
    matchExpiryTimer?.cancel();
    if (mounted) {
      setState(() {
        matchError = false;
        matches = null;
      });
    }
    if (service == null || widget.readOnly) return;
    final now = _now();
    try {
      final result = await service.readMatches(now: now);
      if (!mounted || generation != matchGeneration) return;
      if (_today != DateUtils.dateOnly(_now())) {
        unawaited(_refreshMatch());
        return;
      }
      setState(() {
        matches = result;
        matchError = false;
      });
      _scheduleMatchExpiry(result);
    } catch (_) {
      if (mounted && generation == matchGeneration) {
        setState(() {
          matches = null;
          matchError = true;
        });
      }
    }
  }

  Future<void> _openReminderInsight(bool Function() routeUnchanged) async {
    final service = _matchService;
    if (service == null || widget.readOnly || dismissalBusy) return;
    try {
      final result = await service.readMatches(now: _now());
      final visible = result.visibleExact;
      if (!mounted || !routeUnchanged() || visible.isEmpty) return;
      await _openInsight(visible.first.insight);
    } catch (_) {}
  }

  Future<void> _hideCard(SavedInsight insight) async {
    final service = _matchService;
    if (service == null || dismissalBusy) return;
    final l = AppLocalizations.of(context)!;
    setState(() => dismissalBusy = true);
    try {
      await service.hideCard(insight.id, _now());
      if (!mounted) return;
      await _refreshMatch();
      if (!mounted) return;
      _showUndo(l.carouselCardHidden, (active) async {
        await active.unhideCard(insight.id, _now());
      });
    } catch (_) {
      if (mounted) setState(() => matchError = true);
    } finally {
      if (mounted) setState(() => dismissalBusy = false);
    }
  }

  Future<void> _hideBlock() async {
    final service = _matchService;
    if (service == null || dismissalBusy) return;
    final l = AppLocalizations.of(context)!;
    setState(() => dismissalBusy = true);
    try {
      await service.hideBlock(_now());
      if (!mounted) return;
      await _refreshMatch();
      if (!mounted) return;
      _showUndo(l.carouselBlockHidden, (active) async {
        await active.unhideBlock(_now());
      });
    } catch (_) {
      if (mounted) setState(() => matchError = true);
    } finally {
      if (mounted) setState(() => dismissalBusy = false);
    }
  }

  void _showUndo(
    String message,
    Future<void> Function(InsightMatchService service) action,
  ) {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(
          label: l.libraryUndo,
          onPressed: () {
            final service = _matchService;
            if (service == null) return;
            unawaited(() async {
              try {
                await action(service);
                if (mounted) await _refreshMatch();
              } catch (_) {
                if (mounted) setState(() => matchError = true);
              }
            }());
          },
        ),
      ),
    );
  }

  Future<void> _recordFirstShown(SavedInsight insight) async {
    final service = _matchService;
    final current = matches;
    if (service == null ||
        current == null ||
        current.pinnedFirstId != null ||
        current.firstRecordedId != null ||
        widget.readOnly) {
      return;
    }
    // Only the visible feed tab on the active root route may record a display.
    if (selectedTab != 0 || !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    final today = _today;
    if (DateUtils.dateOnly(current.localDay) != today ||
        today != DateUtils.dateOnly(_now())) {
      return;
    }
    final expires = current.expiresAt;
    if (expires != null && !_now().isBefore(expires)) return;
    final visible = current.visibleExact;
    if (visible.isEmpty || visible.first.insight.id != insight.id) return;
    // Record against the snapshot's local day, never a freshly-read day after
    // midnight, so a delayed callback cannot rotate another day.
    try {
      await service.recordFirstShown(insight.id, current.localDay);
      if (mounted && identical(matches, current)) await _refreshMatch();
    } catch (_) {}
  }

  Future<void> _openInsight(SavedInsight item) async {
    final current = store;
    final insights = _insightStore;
    if (current == null || insights == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InsightDetail(
          store: insights,
          entries: current,
          entryChanges: entryChanges,
          insight: item,
          trashed: false,
          onChanged: _onInsightChanged,
          openEntry: (entry) {
            unawaited(_openEntryFromInsight(entry));
          },
        ),
      ),
    );
    if (mounted) _onInsightChanged();
  }

  Future<void> _openEntryFromInsight(SavedEntry entry) async {
    final current = store;
    if (current == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            EntryDetail(saved: entry, store: current, onChanged: _open),
      ),
    );
    if (!mounted) return;
    entryChanges.value++;
    _onInsightChanged();
  }

  void _onInsightChanged() {
    if (!mounted) return;
    libraryKey.currentState?.reload();
    unawaited(_refreshMatch());
  }

  Future<void> _refreshSummary() async {
    final current = store;
    if (!mounted || widget.readOnly || current == null) return;
    final next = current.readSummary(days: 7, through: _now());
    setState(() {
      summary = next;
    });
    try {
      await next;
    } catch (_) {
      // The preview renders this future's error and offers a retry.
    }
  }

  Future<void> _readScales() async {
    final current = store;
    if (!mounted || current == null) return;
    final generation = ++scaleRequest;
    try {
      final result = await current.scaleCatalog.readAll();
      if (mounted && generation == scaleRequest) {
        setState(() {
          scales = [
            for (final scale in result)
              if (scale.id != summaryScaleId) scale,
          ];
          scaleReadError = false;
        });
      }
    } catch (_) {
      if (mounted && generation == scaleRequest) {
        setState(() => scaleReadError = true);
      }
    }
  }

  Future<void> _reloadScales() async {
    if (!mounted) return;
    setState(() => tabGeneration++);
    await Future.wait([_readScales(), _refreshSummary()]);
  }

  @override
  void initState() {
    super.initState();
    if (!widget.readOnly) {
      WidgetsBinding.instance.addObserver(this);
      _scheduleDayChange();
      cleanupTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        _cleanup();
        if (_today != DateUtils.dateOnly(_now()) || _matchExpired()) {
          _refreshMatch();
        }
      });
    }
    scrollController.addListener(_onScroll);
    _open();
  }

  Future<void> _reloadData() {
    requestGeneration++;
    paging = false;
    pagingFailed = false;
    tabGeneration++;
    return _open();
  }

  Future<void> _open() async {
    if (!mounted) return;
    final generation = ++requestGeneration;
    paging = false;
    pagingFailed = false;
    setState(() {
      loading = true;
      error = false;
      matchGeneration++;
      matches = null;
      matchError = false;
    });
    try {
      if (store == null) {
        final opened = await widget.openStore();
        if (!mounted || generation != requestGeneration) {
          if (!widget.readOnly) await opened.close();
          return;
        }
        store = opened;
      }
      unawaited(_readScales());
      unawaited(_refreshSummary());
      if (!widget.readOnly) await _cleanup();
      final page = await store!.readPage();
      if (!mounted || generation != requestGeneration) return;
      entries
        ..clear()
        ..addAll(page);
      hasMore = page.isNotEmpty;
    } catch (_) {
      if (generation == requestGeneration) error = true;
    }
    if (mounted && generation == requestGeneration) {
      setState(() => loading = false);
      // Проверку границы выполняем после раскладки новой порции,
      // иначе extentAfter ещё старый и чтение пойдёт цепочкой.
      _scheduleAutomaticPageCheck();
      _refreshMatch();
      _PreferencesScope.maybeOf(context)?._openReminder();
    }
  }

  Future<void> _loadMore({bool retry = false}) async {
    if (!mounted ||
        paging ||
        !hasMore ||
        entries.isEmpty ||
        (!retry && pagingFailed)) {
      return;
    }
    final generation = requestGeneration;
    final before = entries.last.entry.date;
    paging = true;
    setState(() {
      loading = true;
      error = false;
      pagingFailed = false;
    });
    try {
      final page = await store!.readPage(before: before);
      if (generation != requestGeneration) return;
      if (mounted) {
        setState(() {
          entries.addAll(page);
          hasMore = page.isNotEmpty;
        });
      }
    } catch (_) {
      if (generation == requestGeneration) {
        error = true;
        pagingFailed = true;
      }
    } finally {
      if (generation == requestGeneration) {
        paging = false;
        if (mounted) setState(() => loading = false);
      }
    }
    if (mounted && generation == requestGeneration && !pagingFailed) {
      // Продолжаем только при выполнении условия границы после раскладки.
      _scheduleAutomaticPageCheck();
    }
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

  bool _matchExpired() {
    final expires = matches?.expiresAt;
    return expires != null && !_now().isBefore(expires);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _cleanup();
      _refreshSummary();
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
    matchExpiryTimer?.cancel();
    scrollController.dispose();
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
        builder: (_) =>
            EntryForm(store: store!, now: widget.now ?? DateTime.now),
      ),
    );
    if (saved == true && mounted) {
      // Сводка-вкладка перечитывает данные после новой записи.
      tabGeneration++;
      entryChanges.value++;
      libraryKey.currentState?.reload();
      await _open();
    }
  }

  Future<void> _newInsight() async {
    final current = store;
    final insights = _insightStore;
    if (!mounted || current == null || insights == null) return;
    final saved = await openNewInsight(
      context,
      store: insights,
      entries: current,
    );
    if (!mounted || saved == null) return;
    libraryKey.currentState?.reload();
    _refreshMatch();
  }

  Future<void> _openLibraryEntry(SavedEntry saved) async {
    final current = store;
    if (current == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            EntryDetail(saved: saved, store: current, onChanged: _open),
      ),
    );
    if (!mounted) return;
    entryChanges.value++;
    _onInsightChanged();
  }

  /// Opens the exact entry ID with a fresh read for the day review route.
  ///
  /// Returns true when the day and summary should be reread: the entry is
  /// missing or trashed, or the existing detail reported a change.
  ///
  /// Actual edits/deletes also run the feed's normal mutation reconciliation,
  /// while a merely unavailable entry only refreshes the day and summary.
  Future<bool> _openEntryFromDayReview(BuildContext context, int id) async {
    final current = store;
    if (current == null) return false;
    var changed = false;
    var mutated = false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _EntryByIdRoute(
          store: current,
          entryId: id,
          readOnly: widget.readOnly,
          now: widget.now,
          onMissing: () => changed = true,
          onChanged: () {
            changed = true;
            mutated = true;
            if (!widget.readOnly) unawaited(_open());
          },
        ),
      ),
    );
    if (mounted && mutated) {
      entryChanges.value++;
      _onInsightChanged();
    }
    return changed;
  }

  Widget _helpedBuilder(BuildContext context, SavedInsight insight) {
    final insights = _insightStore;
    if (insights == null) return const SizedBox.shrink();
    return InsightHelpedButton(
      store: insights,
      insightId: insight.id,
      count: insight.helpedEvents.length,
      onChanged: () async {
        await _refreshMatch();
      },
    );
  }

  Future<void> _openMatches() async {
    final current = store;
    final insights = _insightStore;
    final service = _matchService;
    if (current == null || insights == null || service == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InsightMatchesScreen(
          service: service,
          store: insights,
          entries: current,
          openEntry: (entry) {
            unawaited(_openLibraryEntry(entry));
          },
          entryChanges: entryChanges,
          onChanged: _onInsightChanged,
          now: _now,
          onNewEntry: () {
            unawaited(_newEntry());
          },
        ),
      ),
    );
    if (mounted) _onInsightChanged();
  }

  void _toggleCreateMenu() {
    final prefs = _PreferencesScope.maybeOf(context);
    if (prefs?.saving == true) return;
    if (createMenuOpen) {
      unawaited(_closeCreateMenu());
      return;
    }
    if (prefs?.preferences.insightsEnabled == false) {
      unawaited(_newEntry());
      return;
    }

    final navObject = navBarKey.currentContext?.findRenderObject();
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomInset = navObject is RenderBox
        ? screenHeight - navObject.localToGlobal(Offset.zero).dy + 76
        : 156.0;
    setState(() => createMenuOpen = true);
    final future = showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: AppLocalizations.of(context)!.createMenuClose,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (dialogContext, animation, secondaryAnimation) =>
          _CreateMenuLayer(
            bottomInset: bottomInset,
            onClose: () => Navigator.of(dialogContext).pop(),
            onEntry: () {
              unawaited(_createEntryFromMenu());
            },
            onInsight: () {
              unawaited(_createInsightFromMenu());
            },
          ),
    );
    createMenuFuture = future;
    unawaited(
      future.whenComplete(() {
        createMenuFuture = null;
        if (mounted) setState(() => createMenuOpen = false);
      }),
    );
  }

  Future<void> _closeCreateMenu() async {
    if (!createMenuOpen || !mounted) return;
    final future = createMenuFuture;
    Navigator.of(context, rootNavigator: true).pop();
    if (future != null) await future;
  }

  Future<void> _createEntryFromMenu() async {
    await _closeCreateMenu();
    await _newEntry();
  }

  Future<void> _createInsightFromMenu() async {
    await _closeCreateMenu();
    await _newInsight();
  }

  void _onScroll() {
    _maybeLoadMore();
    if (!scrollController.hasClients) return;
    final position = scrollController.position;
    final shouldShow =
        position.pixels >= position.viewportDimension * 1.5 &&
        position.maxScrollExtent > 0;
    if (showBackToTop != shouldShow && mounted) {
      setState(() => showBackToTop = shouldShow);
    }
  }

  void _maybeLoadMore() {
    if (!mounted ||
        loading ||
        paging ||
        pagingFailed ||
        !hasMore ||
        entries.isEmpty ||
        !scrollController.hasClients) {
      return;
    }
    if (scrollController.position.extentAfter <= 240) _loadMore();
  }

  void _scheduleAutomaticPageCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeLoadMore();
    });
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
        child: Stack(
          children: [
            CustomScrollView(
              controller: scrollController,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: inset.add(
                      const EdgeInsets.only(top: 12, bottom: 12),
                    ),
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
                                      style: theme.textTheme.titleMedium!
                                          .copyWith(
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
                        if (scaleReadError)
                          _ScaleReadError(retry: _reloadScales),
                        if (!widget.readOnly && !error && store != null) ...[
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: diaryGreen,
                                minimumSize: const Size(160, 27),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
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
                          if (matchError) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: Text(l.matchReadError)),
                                TextButton(
                                  onPressed: _refreshMatch,
                                  child: Text(l.retry),
                                ),
                              ],
                            ),
                          ],
                          if (matches case final result?
                              when result.carouselAvailable &&
                                  (_PreferencesScope.maybeOf(context)
                                          ?.preferences
                                          .insightsEnabled ??
                                      true))
                            InsightCarousel(
                              matches: result,
                              onOpenInsight: (insight) {
                                unawaited(_openInsight(insight));
                              },
                              onOpenMatches: () {
                                unawaited(_openMatches());
                              },
                              onHideCard: (insight) {
                                unawaited(_hideCard(insight));
                              },
                              onHideBlock: () {
                                unawaited(_hideBlock());
                              },
                              onFirstShown: (insight) {
                                unawaited(_recordFirstShown(insight));
                              },
                              helpedBuilder: _helpedBuilder,
                            ),
                          if (summary != null)
                            SummaryPreview(
                              store: store!,
                              summary: summary!,
                              retry: _refreshSummary,
                              now: widget.now,
                              dayReviewScalePreferenceStore:
                                  widget.dayReviewScalePreferenceStore,
                              openEntryById: _openEntryFromDayReview,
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
                                  onPressed: () => _loadMore(retry: true),
                                  child: Text(l.retry),
                                ),
                              ],
                            );
                          }
                          if (paging) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (loading) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          return hasMore
                              ? Center(
                                  child: TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: diaryGreen,
                                      minimumSize: const Size(48, 48),
                                      tapTargetSize:
                                          MaterialTapTargetSize.padded,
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
                              scales: scales,
                              readOnly: widget.readOnly,
                              onChanged: _open,
                            ),
                            if (index + 1 < entries.length)
                              const SizedBox(height: 8),
                            if (index == entries.length - 1)
                              Builder(
                                builder: (context) {
                                  _scheduleAutomaticPageCheck();
                                  return const SizedBox.shrink();
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
            if (showBackToTop)
              PositionedDirectional(
                end: 16,
                bottom: 16,
                child: FloatingActionButton(
                  key: const ValueKey('feed-back-to-top'),
                  tooltip: l.backToTop,
                  onPressed: () {
                    scrollController.animateTo(
                      0,
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                    );
                  },
                  child: const Icon(Icons.arrow_upward),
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
    final insights = _insightStore;
    final preferences = _PreferencesScope.maybeOf(context);
    final canWrite = currentStore != null && preferences?.saving != true;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // The bottom bar reserves 12 dp above its visible surface for the raised
    // plus. Keep that transparent strip identical to the current root screen.
    final rootBackground = switch (selectedTab) {
      0 =>
        theme.brightness == Brightness.light
            ? const Color(0xfffbf4f0)
            : colors.surface,
      2 => colors.surfaceContainerLow,
      _ => theme.scaffoldBackgroundColor,
    };
    // Заглушка для вкладок, которым нужен открытый store.
    Widget unavailable() => Scaffold(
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
    );
    return Scaffold(
      backgroundColor: rootBackground,
      body: Stack(
        children: [
          ExcludeSemantics(
            excluding: createMenuOpen,
            child: IndexedStack(
              index: selectedTab,
              children: [
                _feed(context),
                if (currentStore != null)
                  // Новая версия на каждый вход на вкладку: сводка перечитывает данные.
                  SummaryScreen(
                    key: ValueKey(('summary', tabGeneration)),
                    store: currentStore,
                    now: widget.now,
                    dayReviewScalePreferenceStore:
                        widget.dayReviewScalePreferenceStore,
                    openEntryById: _openEntryFromDayReview,
                  )
                else
                  unavailable(),
                if (currentStore != null && insights != null)
                  InsightsScreen(
                    key: libraryKey,
                    store: insights,
                    entries: currentStore,
                    entryChanges: entryChanges,
                    onChanged: _onInsightChanged,
                    onOpenMatches: () {
                      unawaited(_openMatches());
                    },
                    onOpenNewInsight: () {
                      unawaited(_newInsight());
                    },
                    openEntry: (saved) {
                      unawaited(_openLibraryEntry(saved));
                    },
                  )
                else
                  unavailable(),
                _SettingsScreen(root: true, store: currentStore),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: ExcludeSemantics(
        key: navBarKey,
        excluding: createMenuOpen,
        child: NavigationBar(
          selectedIndex: selectedTab,
          onDestinationSelected: (index) {
            if (preferences?.saving == true || createMenuOpen) return;
            setState(() {
              createMenuOpen = false;
              tabGeneration++;
              selectedTab = index;
            });
            if (index == 0) _refreshMatch();
            if (index == 2) libraryKey.currentState?.reload();
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.view_agenda_outlined),
              label: l.feedTitle,
            ),
            NavigationDestination(
              icon: const Icon(Icons.bar_chart),
              label: l.summary,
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
      ),
      floatingActionButtonLocation: const _RootAddLocation(),
      floatingActionButton: Material(
        color: Theme.of(context).brightness == Brightness.light
            ? const Color(0xff28542e)
            : Theme.of(context).colorScheme.primary,
        shape: const CircleBorder(),
        elevation: 4,
        child: SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            key: const ValueKey('root-new-entry'),
            tooltip: l.createMenuTooltip,
            color: Theme.of(context).brightness == Brightness.light
                ? Colors.white
                : Theme.of(context).colorScheme.onPrimary,
            onPressed: canWrite ? _toggleCreateMenu : null,
            icon: AnimatedRotation(
              turns: createMenuOpen ? .125 : 0,
              duration: const Duration(milliseconds: 160),
              child: const Icon(Icons.add, size: 30),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateMenuLayer extends StatelessWidget {
  const _CreateMenuLayer({
    required this.bottomInset,
    required this.onClose,
    required this.onEntry,
    required this.onInsight,
  });

  final double bottomInset;
  final VoidCallback onClose;
  final VoidCallback onEntry;
  final VoidCallback onInsight;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget option({
      required Key key,
      required IconData icon,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
      required Color tint,
    }) => Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: tint, size: 22),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right,
                color: colors.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: l.createMenuTitle,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset),
          child: Material(
            key: const ValueKey('create-menu'),
            elevation: 8,
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.createMenuTitle,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              l.createMenuHint,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('create-menu-close'),
                        tooltip: l.createMenuClose,
                        onPressed: onClose,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  option(
                    key: const ValueKey('create-entry'),
                    icon: Icons.edit_note,
                    title: l.createMenuEntry,
                    subtitle: l.createMenuEntrySubtitle,
                    onTap: onEntry,
                    tint: colors.primary,
                  ),
                  const SizedBox(height: 8),
                  option(
                    key: const ValueKey('create-insight'),
                    icon: Icons.lightbulb_outline,
                    title: l.createMenuInsight,
                    subtitle: l.createMenuInsightSubtitle,
                    onTap: onInsight,
                    tint: Theme.of(context).brightness == Brightness.light
                        ? const Color(0xff9a5a18)
                        : const Color(0xffe7ad6d),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    key: const ValueKey('create-menu-cancel'),
                    onPressed: onClose,
                    child: Text(l.cancel),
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

class _RootAddLocation extends FloatingActionButtonLocation {
  const _RootAddLocation();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) => Offset(
    (geometry.scaffoldSize.width - geometry.floatingActionButtonSize.width) / 2,
    // Кнопка выступает над панелью, не уменьшая высоту ленты.
    geometry.contentBottom - 12,
  );
}

String? _eventTime(BuildContext context, Entry entry) {
  final minute = entry.eventMinuteOfDay;
  if (minute != null) {
    return MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }
  final l = AppLocalizations.of(context)!;
  return switch (entry.historicalEventPeriod) {
    'morning' => l.eventMorning,
    'day' => l.eventDay,
    'evening' => l.eventEvening,
    _ => null,
  };
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.saved,
    required this.store,
    required this.scales,
    required this.readOnly,
    this.onChanged,
  });

  final SavedEntry saved;
  final EntryStore store;
  final List<DiaryScale> scales;
  final bool readOnly;

  /// Refreshes history after a confirmed change or an unconfirmed outcome.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entry = saved.entry;
    final eventTime = _eventTime(context, entry);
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
              _EntryRatingPills(entry: entry, scales: scales),
              if (saved.activities.isNotEmpty) ...[
                const SizedBox(height: 5),
                _ActivityChipsRow(activities: saved.activities),
              ],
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
              if (eventTime != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(eventTime, style: theme.textTheme.bodySmall),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryRatingPills extends StatelessWidget {
  const _EntryRatingPills({required this.entry, required this.scales});

  final Entry entry;
  final List<DiaryScale> scales;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final scale in scales)
          if (entry.ratings.containsKey(scale.id) ||
              (scale.isEnabled && scale.isRequired))
            _ScorePill(
              label: _ratingLabel(l, scale),
              value: entry.ratings[scale.id]?.toString() ?? '—',
              color: scale.color,
              marker: scale.marker,
            ),
        if (entry.sleepMinutes case final minutes?)
          _ScorePill(
            label: l.sleep,
            value: _sleepDuration(l, minutes),
            color: 0xff6b8797,
          ),
      ],
    );
  }
}

String _ratingLabel(AppLocalizations l, DiaryScale scale) {
  final name = diaryScaleName(l, scale);
  return scale.isEnabled ? name : l.entryDisabledScale(name);
}

class _ActivityChipsRow extends StatelessWidget {
  const _ActivityChipsRow({required this.activities});

  final List<Activity> activities;

  static const _gap = 4.0;
  static const _iconSize = 14.0;
  static const _chipPadding = 7.0;
  static const _iconGap = 4.0;
  static const _border = 2.0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.bodySmall!.copyWith(
      fontSize: 11,
      height: 1.1,
      letterSpacing: 0,
    );
    final overflowStyle = style.copyWith(fontWeight: FontWeight.w700);
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);

    double measure(String text, TextStyle textStyle) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: textStyle),
        maxLines: 1,
        textDirection: textDirection,
        textScaler: textScaler,
      )..layout();
      return painter.width;
    }

    double chipWidth(String name) =>
        _chipPadding * 2 +
        _iconSize +
        _iconGap +
        _border +
        measure(name, style);
    double overflowWidth(int count) =>
        _chipPadding * 2 +
        _border +
        measure(l.entryActivitiesOverflow(count), overflowStyle);

    return LayoutBuilder(
      builder: (context, constraints) {
        final widths = [
          for (final activity in activities)
            chipWidth(activityDisplayName(l, activity)),
        ];
        var shown = 0;
        for (var candidate = activities.length; candidate >= 0; candidate--) {
          final hidden = activities.length - candidate;
          var used = 0.0;
          for (var index = 0; index < candidate; index++) {
            used += widths[index];
            if (index > 0) used += _gap;
          }
          if (hidden > 0) {
            if (candidate > 0) used += _gap;
            used += overflowWidth(hidden);
          }
          if (used <= constraints.maxWidth - 2) {
            shown = candidate;
            break;
          }
        }
        final hidden = activities.length - shown;
        return SizedBox(
          width: constraints.maxWidth,
          child: ClipRect(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < shown; index++) ...[
                  if (index > 0) const SizedBox(width: _gap),
                  _ActivityChip(activity: activities[index], style: style),
                ],
                if (hidden > 0) ...[
                  if (shown > 0) const SizedBox(width: _gap),
                  Container(
                    key: const ValueKey('feed-activities-overflow'),
                    padding: EdgeInsets.symmetric(
                      horizontal: _chipPadding,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      border: Border.all(color: colors.primary),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      l.entryActivitiesOverflow(hidden),
                      maxLines: 1,
                      softWrap: false,
                      style: overflowStyle.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ActivityChip extends StatelessWidget {
  const _ActivityChip({required this.activity, required this.style});

  final Activity activity;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: _ActivityChipsRow._chipPadding,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: _ActivityChipsRow._iconSize,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ActivityGlyph(
                icon: activity.icon,
                size: _ActivityChipsRow._iconSize,
              ),
            ),
          ),
          const SizedBox(width: _ActivityChipsRow._iconGap),
          Text(
            activityDisplayName(AppLocalizations.of(context)!, activity),
            maxLines: 1,
            softWrap: false,
            style: style,
          ),
        ],
      ),
    );
  }
}

class _ScorePill extends StatelessWidget {
  const _ScorePill({
    required this.label,
    required this.color,
    this.marker,
    this.value,
  });

  final String label;
  final int color;
  final ScaleMarker? marker;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final colors = _scoreColors(context, color);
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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (marker case final shape?) ...[
              ExcludeSemantics(
                child: DiaryScaleMarker(
                  marker: shape,
                  color: colors.track.toARGB32(),
                  size: 12,
                ),
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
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
                style: style.copyWith(
                  color: colors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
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
  const EntryForm({
    super.key,
    required this.store,
    this.initial,
    this.now = DateTime.now,
  });
  final EntryStore store;

  /// Источник текущего времени; в тестах подменяется.
  final DateTime Function() now;

  /// Заполненная запись для правки; null — создание новой.
  final SavedEntry? initial;
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  final formKey = GlobalKey<FormState>();
  final scoreControllers = <String, TextEditingController>{};
  List<DiaryScale> scales = const [];
  bool loadingScales = true;
  bool scaleReadError = false;
  int scaleRequest = 0;
  final hours = TextEditingController();
  final minutes = TextEditingController();
  final note = TextEditingController();
  final scorePointers = <int, TextEditingController>{};
  final startingScores = <TextEditingController>{};
  late DateTime date;
  bool dateSelected = false;
  int? eventMinuteOfDay;
  StateLabel? stateLabel;
  bool dirty = false;
  bool sleepChanged = false;
  bool selectingActivities = false;
  Set<int> activityIds = const {};
  bool saving = false;
  bool saveError = false;
  bool saveUnknown = false;
  bool leaving = false;

  @override
  void initState() {
    super.initState();
    date = DateUtils.dateOnly(widget.now());
    _loadScales();
    final initial = widget.initial;
    if (initial == null) return;
    final entry = initial.entry;
    date = entry.date;
    eventMinuteOfDay = entry.eventMinuteOfDay;
    stateLabel = entry.stateLabel;
    final sleep = entry.sleepMinutes;
    if (sleep != null) {
      hours.text = '${sleep ~/ 60}';
      minutes.text = '${sleep % 60}';
    }
    note.text = entry.note ?? '';
  }

  Future<void> _loadScales() async {
    if (!mounted) return;
    final generation = ++scaleRequest;
    setState(() {
      loadingScales = true;
      scaleReadError = false;
    });
    try {
      final all = await widget.store.scaleCatalog.readAll();
      if (!mounted || generation != scaleRequest) return;
      final original = widget.initial?.entry.ratings;
      final visible = [
        for (final scale in all)
          if (scale.id != summaryScaleId &&
              (scale.isEnabled || original?.containsKey(scale.id) == true))
            scale,
      ];
      for (final scale in visible) {
        scoreControllers.putIfAbsent(
          scale.id,
          () => TextEditingController(text: original?[scale.id]?.toString()),
        );
      }
      setState(() {
        scales = visible;
        loadingScales = false;
      });
    } catch (_) {
      if (mounted && generation == scaleRequest) {
        setState(() {
          scaleReadError = true;
          loadingScales = false;
        });
      }
    }
  }

  @override
  void dispose() {
    for (final controller in [
      ...scoreControllers.values,
      hours,
      minutes,
      note,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _backFromPicker() {
    if (!selectingActivities || saving || leaving) return;
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => selectingActivities = false);
  }

  void _close(Object? result) {
    if (leaving) return;
    setState(() => leaving = true);
    Navigator.of(context).pop(result);
  }

  Future<void> _exit() async {
    if (saving || leaving) return;
    if (!dirty) {
      _close(saveUnknown);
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
    if (discard == true && mounted) _close(saveUnknown);
  }

  void _next() {
    if (selectingActivities || leaving || loadingScales || scaleReadError) {
      return;
    }
    if (!formKey.currentState!.validate() ||
        _validatedDate(widget.now()) == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => selectingActivities = true);
  }

  DateTime? _validatedDate(DateTime now) {
    final today = DateUtils.dateOnly(now);
    final effectiveDate = widget.initial == null && !dateSelected
        ? today
        : date;
    if (effectiveDate.isAfter(today)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.futureDate)),
      );
      return null;
    }
    final sameDay = DateUtils.isSameDay(effectiveDate, today);
    final minute = eventMinuteOfDay;
    final l = AppLocalizations.of(context)!;
    if (widget.initial == null && !sameDay && minute == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.pastTimeRequired)));
      return null;
    }
    if (sameDay && minute != null && minute > now.hour * 60 + now.minute) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.futureTime)));
      return null;
    }
    return effectiveDate;
  }

  Future<void> _checkHistory() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) =>
          HistoryScreen(openStore: () async => widget.store, readOnly: true),
    ),
  );

  Future<void> _save() async {
    if (saving || saveUnknown || leaving || loadingScales || scaleReadError) {
      return;
    }
    final initial = widget.initial;
    if (initial == null && !selectingActivities) return;
    if (initial != null && !formKey.currentState!.validate()) return;
    final savedAt = widget.now();
    final effectiveDate = _validatedDate(savedAt);
    if (effectiveDate == null) return;
    final ratings = <String, int>{
      for (final scale in scales)
        scale.id: ?int.tryParse(scoreControllers[scale.id]!.text),
    };
    final hasSleep = hours.text.isNotEmpty || minutes.text.isNotEmpty;
    if (ratings.isEmpty &&
        !hasSleep &&
        note.text.trim().isEmpty &&
        stateLabel == null &&
        activityIds.isEmpty &&
        (initial?.activities.isEmpty ?? true)) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.emptyDiaryEntry)),
      );
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      saving = true;
      saveError = false;
    });
    final entry = Entry(
      date: effectiveDate,
      ratings: ratings,
      sleepMinutes: hasSleep
          ? (int.tryParse(hours.text) ?? 0) * 60 +
                (int.tryParse(minutes.text) ?? 0)
          : null,
      note: note.text.isEmpty ? null : note.text,
      stateLabel: stateLabel,
      eventMinuteOfDay:
          eventMinuteOfDay ??
          (initial == null && DateUtils.isSameDay(effectiveDate, savedAt)
              ? savedAt.hour * 60 + savedAt.minute
              : null),
      historicalEventPeriod: initial?.entry.historicalEventPeriod,
    );
    try {
      if (initial == null) {
        await widget.store.create(
          entry,
          savedAt: savedAt,
          activityIds: activityIds,
        );
      } else {
        final saved = await widget.store.update(initial, entry);
        if (mounted) _close(saved);
        return;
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
    if (mounted) _close(true);
  }

  Widget _withBackHandling(Widget child) => PopScope(
    canPop: leaving,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        leaving = true;
      } else if (selectingActivities) {
        _backFromPicker();
      } else {
        _exit();
      }
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    if (selectingActivities) {
      return _withBackHandling(
        ActivityPicker(
          catalog: widget.store.activityCatalog,
          selection: activityIds,
          onSelectionChanged: (selection) {
            if (!selectingActivities || saving || leaving) return;
            setState(() {
              activityIds = selection;
              dirty = true;
            });
          },
          onSave: _save,
          onBack: _backFromPicker,
          saving: saving,
          saveError: saveError,
          saveUnknown: saveUnknown,
          onCheckHistory: saveUnknown ? _checkHistory : null,
        ),
      );
    }
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final material = MaterialLocalizations.of(context);
    Widget score(DiaryScale scale) {
      final controller = scoreControllers[scale.id]!;
      final required = widget.initial == null && scale.isRequired;
      final label = _ratingLabel(l, scale);
      final shades = _scoreColors(context, scale.color);
      final number = int.tryParse(controller.text);
      final selected = number != null && number >= 0 && number <= 10;
      final fieldLabel = '$label (0–10)';
      final inactiveTrack = colors.onSurfaceVariant.withValues(alpha: 0.33);
      return FormField<String>(
        key: ValueKey(scale.id),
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
                  if (required)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: ExcludeSemantics(
                        child: Text('*', style: theme.textTheme.titleMedium),
                      ),
                    ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Tooltip(
                        message: required ? l.scaleRequired : l.scaleOptional,
                        child: _ScorePill(
                          label: label,
                          color: scale.color,
                          marker: scale.marker,
                        ),
                      ),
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

    final appBar = AppBar(
      title: Text(widget.initial == null ? l.newEntry : l.editEntry),
      actions: [_SettingsButton(onScalesChanged: _loadScales)],
    );
    if (loadingScales || scaleReadError) {
      return _withBackHandling(
        Scaffold(
          appBar: appBar,
          body: Center(
            child: loadingScales
                ? const CircularProgressIndicator()
                : _ScaleReadError(retry: _loadScales),
          ),
        ),
      );
    }

    return _withBackHandling(
      Scaffold(
        appBar: appBar,
        body: SafeArea(
          top: false,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              key: const PageStorageKey('entry-form-scroll'),
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final today = DateUtils.dateOnly(widget.now());
                      final yesterday = DateTime(
                        today.year,
                        today.month,
                        today.day - 1,
                      );
                      final relative = date == today
                          ? l.today
                          : date == yesterday
                          ? l.yesterday
                          : null;
                      final fullDate = _entryDay(context, date);
                      final shortDate = relative == null
                          ? DateFormat.yMMMd(l.localeName).format(date)
                          : '$relative, ${DateFormat.MMMd(l.localeName).format(date)}';
                      final timeLabel = eventMinuteOfDay == null
                          ? (widget.initial == null && date == today
                                ? l.eventNow
                                : l.eventTime)
                          : material.formatTimeOfDay(
                              TimeOfDay(
                                hour: eventMinuteOfDay! ~/ 60,
                                minute: eventMinuteOfDay! % 60,
                              ),
                              alwaysUse24HourFormat:
                                  MediaQuery.alwaysUse24HourFormatOf(context),
                            );
                      final textStyle = theme.textTheme.labelLarge!.copyWith(
                        inherit: false,
                        color: colors.onPrimaryContainer,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      );
                      double textWidth(String text) {
                        final painter = TextPainter(
                          text: TextSpan(text: text, style: textStyle),
                          textDirection: Directionality.of(context),
                          textScaler: MediaQuery.textScalerOf(context),
                          maxLines: 1,
                        )..layout();
                        final width = painter.width;
                        painter.dispose();
                        return width;
                      }

                      final stacked =
                          constraints.maxWidth < 260 ||
                          MediaQuery.textScalerOf(context).scale(1) > 1.2;
                      final timeWidth = (textWidth(timeLabel) + 19 + 8 + 16 + 4)
                          .clamp(88.0, constraints.maxWidth);
                      final dateMaxWidth = stacked
                          ? constraints.maxWidth
                          : constraints.maxWidth - timeWidth - 10;
                      final dateLabel =
                          textWidth(fullDate) + 17 + 8 + 16 + 4 <= dateMaxWidth
                          ? fullDate
                          : shortDate;
                      final dateWidth = (textWidth(dateLabel) + 17 + 8 + 16 + 4)
                          .clamp(48.0, dateMaxWidth);
                      final buttonStyle = TextButton.styleFrom(
                        foregroundColor: colors.onPrimaryContainer,
                        backgroundColor: colors.primaryContainer,
                        minimumSize: const Size(48, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        textStyle: textStyle,
                      );
                      final dateButton = TextButton.icon(
                        key: const ValueKey('event-date'),
                        style: buttonStyle,
                        onPressed: saving
                            ? null
                            : () async {
                                final today = DateUtils.dateOnly(widget.now());
                                final selected = await showDatePicker(
                                  context: context,
                                  initialDate: date.isAfter(today)
                                      ? today
                                      : date,
                                  firstDate: DateTime(1),
                                  lastDate: today,
                                );
                                if (selected != null && mounted) {
                                  ScaffoldMessenger.of(this.context)
                                      .hideCurrentSnackBar();
                                  setState(() {
                                    date = selected;
                                    dateSelected = true;
                                    dirty = true;
                                  });
                                }
                              },
                        icon: const Icon(Icons.calendar_today, size: 17),
                        label: Text(
                          dateLabel,
                          style: textStyle,
                          semanticsLabel:
                              '${l.date}: ${_entryDay(context, date)}',
                        ),
                      );
                      final timeButton = TextButton.icon(
                        key: const ValueKey('event-time'),
                        style: buttonStyle,
                        onPressed: saving
                            ? null
                            : () async {
                                final selected = await showTimePicker(
                                  context: context,
                                  initialTime: eventMinuteOfDay == null
                                      ? TimeOfDay.fromDateTime(widget.now())
                                      : TimeOfDay(
                                          hour: eventMinuteOfDay! ~/ 60,
                                          minute: eventMinuteOfDay! % 60,
                                        ),
                                );
                                if (selected != null && mounted) {
                                  ScaffoldMessenger.of(this.context)
                                      .hideCurrentSnackBar();
                                  setState(() {
                                    eventMinuteOfDay =
                                        selected.hour * 60 + selected.minute;
                                    dirty = true;
                                  });
                                }
                              },
                        icon: const Icon(Icons.access_time, size: 19),
                        label: Text(
                          timeLabel,
                          style: textStyle,
                          maxLines: 1,
                          semanticsLabel: '${l.eventTime}: $timeLabel',
                        ),
                      );
                      if (stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: dateWidth, child: dateButton),
                            SizedBox(width: timeWidth, child: timeButton),
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: dateWidth, child: dateButton),
                          const SizedBox(width: 10),
                          SizedBox(width: timeWidth, child: timeButton),
                        ],
                      );
                    },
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
                    widget.initial == null &&
                            scales.any((scale) => scale.isRequired)
                        ? l.entryRequiredLegend
                        : l.formSubtitle,
                    style: theme.textTheme.bodyLarge!.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final scale in scales) score(scale),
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
                      textCapitalization: TextCapitalization.sentences,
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
                      onPressed: _checkHistory,
                      child: Text(l.checkHistory),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton(
                    key: widget.initial == null
                        ? const ValueKey('entry-next')
                        : null,
                    onPressed: widget.initial == null
                        ? _next
                        : saving || saveUnknown
                        ? null
                        : _save,
                    child: Text(
                      widget.initial == null ? l.entryNext : l.saveChanges,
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

/// Loads one active entry by ID before showing the existing full detail route.
///
/// Missing or trashed entries show their own unavailable page instead of a
/// stale row snapshot; read failures show a distinct retry page.
class _EntryByIdRoute extends StatefulWidget {
  const _EntryByIdRoute({
    required this.store,
    required this.entryId,
    required this.readOnly,
    required this.onMissing,
    required this.onChanged,
    this.now,
  });

  final EntryStore store;
  final int entryId;
  final bool readOnly;
  final VoidCallback onMissing;
  final VoidCallback onChanged;
  final DateTime Function()? now;

  @override
  State<_EntryByIdRoute> createState() => _EntryByIdRouteState();
}

class _EntryByIdRouteState extends State<_EntryByIdRoute> {
  int _generation = 0;
  bool _loading = true;
  bool _failed = false;
  SavedEntry? _saved;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final saved = await widget.store.readById(widget.entryId);
      if (!mounted || generation != _generation) return;
      if (saved == null) {
        widget.onMissing();
        setState(() => _loading = false);
      } else {
        setState(() {
          _saved = saved;
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _retry() {
    setState(() {
      _loading = true;
      _failed = false;
      _saved = null;
    });
    unawaited(_load());
  }

  Widget _message(
    BuildContext context,
    Key key, {
    required IconData icon,
    required String text,
    Widget? action,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 32, color: colors.error),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 12), action],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    if (_saved case final saved?) {
      return EntryDetail(
        saved: saved,
        store: widget.store,
        readOnly: widget.readOnly,
        now: widget.now,
        onChanged: widget.onChanged,
      );
    }
    final Widget body;
    if (_loading) {
      body = const CircularProgressIndicator(
        key: ValueKey('day-review-entry-loading'),
      );
    } else if (_failed) {
      body = _message(
        context,
        const ValueKey('day-review-entry-error'),
        icon: Icons.error_outline,
        text: l.historyError,
        action: FilledButton.tonal(
          key: const ValueKey('day-review-entry-retry'),
          onPressed: _retry,
          child: Text(l.retry),
        ),
      );
    } else {
      body = Column(
        key: const ValueKey('day-review-entry-unavailable'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.event_busy_outlined,
            size: 32,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 12),
          Text(
            l.dayReviewEntryMissingTitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            l.dayReviewEntryMissingText,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.detail)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: body,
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
    this.now,
    this.onChanged,
  });
  final SavedEntry saved;
  final EntryStore store;
  final bool readOnly;
  final DateTime Function()? now;
  final VoidCallback? onChanged;
  @override
  State<EntryDetail> createState() => _EntryDetailState();
}

class _EntryDetailState extends State<EntryDetail> {
  late SavedEntry saved = widget.saved;
  bool deleting = false;
  late Future<List<DiaryScale>> scales = widget.store.scaleCatalog.readAll();

  void _readScales() {
    setState(() {
      scales = widget.store.scaleCatalog.readAll();
    });
  }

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
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(
        builder: (_) => EntryForm(
          store: widget.store,
          initial: saved,
          now: widget.now ?? DateTime.now,
        ),
      ),
    );
    if (!mounted) return;
    _readScales();
    if (result == null || result == false) return;
    if (result is! SavedEntry && result != true) return;
    widget.onChanged?.call();
    if (result is SavedEntry) {
      setState(() => saved = result);
      return;
    }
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

  Future<void> _editActivities() async {
    final updated = await Navigator.of(context).push<SavedEntry>(
      MaterialPageRoute(
        builder: (_) =>
            _EntryActivitiesEditor(saved: saved, store: widget.store),
      ),
    );
    if (updated == null || !mounted) return;
    setState(() => saved = updated);
    widget.onChanged?.call();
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
            if (_eventTime(context, entry) case final value?)
              line(l.eventTime, value),
            FutureBuilder<List<DiaryScale>>(
              future: scales,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _ScaleReadError(retry: _readScales);
                }
                final definitions = snapshot.requireData;
                final used = [
                  for (final scale in definitions)
                    if (entry.ratings.containsKey(scale.id) &&
                        scale.contribution != ScaleContribution.none)
                      _ratingLabel(l, scale),
                ];
                final score = HistorySummary.scoreEntry(
                  entry.ratings,
                  definitions,
                );
                final formatted = score == null
                    ? '—'
                    : NumberFormat('0.#', l.localeName).format(score);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final scale in definitions)
                      if (scale.id != summaryScaleId &&
                          (scale.isEnabled ||
                              entry.ratings.containsKey(scale.id)))
                        line(
                          _ratingLabel(l, scale),
                          entry.ratings[scale.id]?.toString() ?? '—',
                        ),
                    line(l.summaryOverall, formatted),
                    line(
                      l.entryScoreCount(used.length),
                      used.isEmpty ? '—' : used.join(', '),
                    ),
                    Text(l.entryScoreRule),
                    const SizedBox(height: 12),
                  ],
                );
              },
            ),
            line(
              l.sleep,
              entry.sleepMinutes == null
                  ? '—'
                  : _sleepDuration(l, entry.sleepMinutes!),
            ),
            Text(l.note, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(entry.note ?? '—', softWrap: true),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                l.entryActivitiesTitle(saved.activities.length),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            if (saved.activities.isEmpty)
              Text(l.entryActivitiesEmpty)
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final activity in saved.activities)
                    _DetailActivityChip(activity: activity),
                ],
              ),
            if (saved.activities.any((activity) => activity.archived)) ...[
              const SizedBox(height: 8),
              Text(
                l.entryActivitiesArchivedHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (!widget.readOnly) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                key: const ValueKey('entry-edit-activities'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  visualDensity: VisualDensity.standard,
                ),
                onPressed: deleting ? null : _editActivities,
                child: Text(l.entryEditActivities),
              ),
            ],
            if (created != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  '${l.added}: ${material.formatFullDate(created)} ${material.formatTimeOfDay(TimeOfDay.fromDateTime(created))}',
                ),
              )
            else if (widget.saved.historicalCreatedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text('${l.added}: ${widget.saved.historicalCreatedAt}'),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailActivityChip extends StatelessWidget {
  const _DetailActivityChip({required this.activity});

  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 20,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ActivityGlyph(icon: activity.icon, size: 20),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(child: Text(activityDisplayName(l, activity))),
          if (activity.archived) ...[
            const SizedBox(width: 8),
            const ActivityArchivedBadge(),
          ],
        ],
      ),
    );
  }
}

class _EntryActivitiesEditor extends StatefulWidget {
  const _EntryActivitiesEditor({required this.saved, required this.store});

  final SavedEntry saved;
  final EntryStore store;

  @override
  State<_EntryActivitiesEditor> createState() => _EntryActivitiesEditorState();
}

class _EntryActivitiesEditorState extends State<_EntryActivitiesEditor> {
  late Set<int> selection = {
    for (final activity in widget.saved.activities) activity.id,
  };
  late final Set<int> retainedArchivedIds = {
    for (final activity in widget.saved.activities)
      if (activity.archived) activity.id,
  };
  bool saving = false;
  bool saveError = false;

  Future<void> _save() async {
    if (saving) return;
    setState(() {
      saving = true;
      saveError = false;
    });
    try {
      final updated = await widget.store.replaceActivities(
        widget.saved.id,
        selection,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          saveError = true;
        });
      }
    }
  }

  void _back() {
    if (saving) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: ActivityPicker(
      catalog: widget.store.activityCatalog,
      selection: selection,
      retainedArchivedIds: retainedArchivedIds,
      onSelectionChanged: (next) {
        if (!saving) setState(() => selection = next);
      },
      onSave: _save,
      onBack: _back,
      saving: saving,
      saveError: saveError,
    ),
  );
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
  List<DiaryScale> scales = const [];
  bool scaleReadError = false;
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
    final scaleRead = _readScales();
    try {
      final result = await widget.store.readTrash();
      final definitions = await scaleRead;
      if (mounted && current == request) {
        setState(() {
          entries = result;
          scales = definitions ?? const [];
          scaleReadError = definitions == null;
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

  Future<List<DiaryScale>?> _readScales() async {
    try {
      return await widget.store.scaleCatalog.readAll();
    } catch (_) {
      return null;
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.trashCount(entries.length),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (scaleReadError) _ScaleReadError(retry: _load),
                        ],
                      ),
                    );
                  }
                  final saved = entries[index - 1];
                  final entry = saved.entry;
                  return ListTile(
                    title: Text(_entryDay(context, entry.date)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _EntryRatingPills(entry: entry, scales: scales),
                        if (saved.activities.isNotEmpty)
                          _ActivityChipsRow(activities: saved.activities),
                        if (entry.note case final note?)
                          Text(
                            note,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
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
