import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:intl/intl.dart' show DateFormat;

import '../l10n/app_localizations.dart';
import '../preferences/preferences_store.dart';
import '../scales/diary_scale.dart';
import 'day_review_content.dart';
import 'day_review_data.dart';
import 'entry.dart';
import 'entry_repository.dart';
import 'history_summary.dart';

/// Localized plural phrase shared by the summary count column and day rows.
String dayReviewEntryCount(BuildContext context, int count) =>
    AppLocalizations.of(context)!.dayReviewEntryCount(count);

/// Civil day arithmetic independent of daylight-saving transitions.
int _civilDayNumber(DateTime date) => DateTime.utc(
  date.year,
  date.month,
  date.day,
).difference(DateTime.utc(1, 1, 1)).inDays;

/// Converts a supported civil day number back to a local calendar date.
///
/// If a whole local date was skipped by a historical offset change, the UTC
/// date is kept, matching [SummaryWindow]'s supported-calendar behaviour.
DateTime _civilDate(int dayNumber) {
  final utc = DateTime.utc(1, 1, 1).add(Duration(days: dayNumber));
  final local = DateTime(utc.year, utc.month, utc.day);
  return local.year == utc.year &&
          local.month == utc.month &&
          local.day == utc.day
      ? local
      : utc;
}

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Read-only day review reached from a non-empty summary row.
///
/// This shell owns date navigation, scale selection, loading, empty and retry
/// states. Chart, comparison, timeline and entry routes live in the loaded
/// page.
class DayReviewScreen extends StatefulWidget {
  const DayReviewScreen({
    super.key,
    required this.store,
    required this.initialDate,
    this.now,
    this.scales,
    this.scalePreferenceStore,
    this.openEntryById,
  });

  final EntryStore store;
  final DateTime initialDate;
  final DateTime Function()? now;

  /// Catalog definitions already loaded by the caller. When null the screen
  /// reads the store's scale catalog.
  final List<DiaryScale>? scales;

  /// Device-local scale selection. Null keeps the selection in memory.
  final DayReviewScalePreferenceStore? scalePreferenceStore;

  /// Opens the full entry detail for an entry ID and reports whether the day
  /// must be reread because the entry changed or became unavailable.
  final Future<bool> Function(BuildContext context, int id)? openEntryById;

  @override
  State<DayReviewScreen> createState() => _DayReviewScreenState();
}

class _DayReviewScreenState extends State<DayReviewScreen>
    with WidgetsBindingObserver {
  late final PageController _pages;
  late int _pageIndex;
  late int _lastIndex;
  List<DiaryScale>? _scales;
  Set<String>? _storedScaleIds;
  bool _preparing = true;
  Future<void> _selectionWrite = Future<void>.value();

  DateTime _readToday() => DateUtils.dateOnly((widget.now ?? DateTime.now)());

  int _clampIndex(int index, {int? maxIndex}) {
    final last = maxIndex ?? _civilDayNumber(_readToday());
    if (index < 0) return 0;
    if (index > last) return last;
    return index;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastIndex = _civilDayNumber(_readToday());
    _pageIndex = _clampIndex(
      _civilDayNumber(widget.initialDate),
      maxIndex: _lastIndex,
    );
    _pages = PageController(initialPage: _pageIndex);
    _scales = widget.scales;
    _preparing = widget.scales == null || widget.scalePreferenceStore != null;
    if (_preparing) unawaited(_prepare());
  }

  Future<void> _prepare() async {
    List<DiaryScale>? scales = widget.scales;
    if (scales == null) {
      try {
        scales = await widget.store.scaleCatalog.readAll();
      } catch (_) {
        scales = const [];
      }
    }
    Set<String>? stored;
    final preferences = widget.scalePreferenceStore;
    if (preferences != null) {
      try {
        stored = await preferences.readSelectedScaleIds();
      } catch (_) {
        stored = null;
      }
    }
    if (!mounted) return;
    setState(() {
      _scales = List.unmodifiable(scales!);
      _storedScaleIds = stored;
      _preparing = false;
    });
  }

  List<DiaryScale> get _allScales => _scales ?? const [];

  List<DiaryScale> get _activeScales => [
    for (final scale in _allScales)
      if (scale.isEnabled) scale,
  ];

  Set<String> get _defaultSelection =>
      _activeScales.any((scale) => scale.id == 'mood') ? {'mood'} : {};

  Set<String> get _effectiveSelection {
    final active = {for (final scale in _activeScales) scale.id};
    final chosen = _storedScaleIds ?? _defaultSelection;
    return {
      for (final id in chosen)
        if (active.contains(id)) id,
    };
  }

  List<String> get _selectedScaleIds => [
    for (final scale in _activeScales)
      if (_effectiveSelection.contains(scale.id)) scale.id,
  ];

  void _toggleScale(String id) {
    final next = Set<String>.of(_storedScaleIds ?? _defaultSelection);
    if (!next.remove(id)) next.add(id);
    setState(() => _storedScaleIds = next);
    final preferences = widget.scalePreferenceStore;
    if (preferences == null) return;
    final snapshot = Set<String>.of(next);
    _selectionWrite = _selectionWrite.then((_) async {
      try {
        await preferences.writeSelectedScaleIds(snapshot);
      } catch (_) {
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.dayReviewScaleSaveError,
            ),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final maxIndex = _civilDayNumber(_readToday());
    if (maxIndex == _lastIndex) return;
    if (_pageIndex > maxIndex) {
      _goToIndex(maxIndex);
    } else {
      setState(() => _lastIndex = maxIndex);
    }
  }

  void _goToIndex(int index) {
    final maxIndex = _civilDayNumber(_readToday());
    final target = _clampIndex(index, maxIndex: maxIndex);
    if (target == _pageIndex && maxIndex == _lastIndex) return;
    if (target != _pageIndex) {
      setState(() {
        _pageIndex = target;
        _lastIndex = maxIndex;
      });
      if (_pages.hasClients) _pages.jumpToPage(target);
    } else {
      setState(() => _lastIndex = maxIndex);
    }
  }

  void _step(int delta) => _goToIndex(_pageIndex + delta);

  void _onPageChanged(int index) {
    final maxIndex = _civilDayNumber(_readToday());
    final target = _clampIndex(index, maxIndex: maxIndex);
    if (target == _pageIndex) return;
    setState(() {
      _pageIndex = target;
      _lastIndex = maxIndex;
    });
  }

  Future<void> _chooseDate() async {
    final maxIndex = _civilDayNumber(_readToday());
    final initial = _civilDate(_clampIndex(_pageIndex, maxIndex: maxIndex));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: SummaryWindow.earliestDate,
      lastDate: _readToday(),
    );
    if (!mounted || picked == null) return;
    _goToIndex(_civilDayNumber(DateUtils.dateOnly(picked)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final material = MaterialLocalizations.of(context);
    final maxIndex = _civilDayNumber(_readToday());
    // The clock may have moved while this route was covered.
    final pageIndex = _clampIndex(_pageIndex, maxIndex: maxIndex);
    final date = _civilDate(pageIndex);
    final dateTitle = DateFormat.MMMMd(l.localeName).format(date);
    final dateSubtitle =
        '${DateFormat.EEEE(l.localeName).format(date)} · ${date.year}';
    final fullDate = material.formatFullDate(date);
    final canPrevious = pageIndex > 0;
    final canNext = pageIndex < maxIndex;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.dayReviewTitle),
        centerTitle: true,
        iconTheme: IconThemeData(color: colors.primary),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    key: const ValueKey('day-review-previous'),
                    tooltip: l.dayReviewPreviousDay,
                    onPressed: canPrevious ? () => _step(-1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: l.dayReviewChooseDate(fullDate),
                      excludeSemantics: true,
                      onTap: _chooseDate,
                      child: FilledButton.tonal(
                        key: const ValueKey('day-review-date'),
                        onPressed: _chooseDate,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 54),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    dateTitle,
                                    key: const ValueKey(
                                      'day-review-date-title',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      height: 1.2,
                                    ),
                                  ),
                                  Text(
                                    dateSubtitle,
                                    key: const ValueKey(
                                      'day-review-date-subtitle',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('day-review-next'),
                    tooltip: l.dayReviewNextDay,
                    onPressed: canNext ? () => _step(1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            if (!_preparing)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: DayReviewScaleSelector(
                  scales: _activeScales,
                  selectedIds: _effectiveSelection,
                  onToggle: _toggleScale,
                ),
              ),
            Expanded(
              child: _preparing
                  ? const Center(
                      child: CircularProgressIndicator(
                        key: ValueKey('day-review-preparing'),
                      ),
                    )
                  : PageView.builder(
                      key: const ValueKey('day-review-pages'),
                      controller: _pages,
                      itemCount: maxIndex + 1,
                      onPageChanged: _onPageChanged,
                      itemBuilder: (context, index) {
                        final day = _civilDate(index);
                        return _DayReviewPage(
                          key: ValueKey('day-review-page-${_dateKey(day)}'),
                          store: widget.store,
                          date: day,
                          scales: _allScales,
                          selectedScaleIds: _selectedScaleIds,
                          openEntryById: widget.openEntryById,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayReviewPage extends StatefulWidget {
  const _DayReviewPage({
    super.key,
    required this.store,
    required this.date,
    required this.scales,
    required this.selectedScaleIds,
    this.openEntryById,
  });

  final EntryStore store;
  final DateTime date;
  final List<DiaryScale> scales;
  final List<String> selectedScaleIds;
  final Future<bool> Function(BuildContext context, int id)? openEntryById;

  @override
  State<_DayReviewPage> createState() => _DayReviewPageState();
}

class _DayReviewPageState extends State<_DayReviewPage> {
  final _scroll = ScrollController();
  int _generation = 0;
  bool _loading = true;
  bool _failed = false;
  bool _openingEntry = false;
  List<SavedEntry>? _entries;
  DayReviewProjection? _projection;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _DayReviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date || oldWidget.store != widget.store) {
      _start();
    } else if (!_loading &&
        _entries != null &&
        (!listEquals(oldWidget.scales, widget.scales) ||
            !listEquals(oldWidget.selectedScaleIds, widget.selectedScaleIds))) {
      setState(_rebuildProjection);
    }
  }

  void _rebuildProjection() {
    final entries = _entries;
    if (entries == null) return;
    _projection = DayReviewProjection.fromEntries(
      date: widget.date,
      entries: entries,
      selectedScaleIds: widget.selectedScaleIds,
      scales: widget.scales,
    );
  }

  void _start() {
    final generation = ++_generation;
    _loading = true;
    _failed = false;
    _entries = null;
    _projection = null;
    unawaited(_read(generation));
  }

  void _retry() => setState(_start);

  Future<void> _openEntry(int id) async {
    if (_openingEntry) return;
    final open = widget.openEntryById;
    if (open == null) return;
    _openingEntry = true;
    try {
      final changed = await open(context, id);
      if (!mounted) return;
      if (changed) await _refresh();
    } finally {
      _openingEntry = false;
    }
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    try {
      final entries = await widget.store.readDay(widget.date);
      if (!mounted || generation != _generation) return;
      setState(() {
        _entries = entries;
        _failed = false;
        _loading = false;
        _rebuildProjection();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _clampScroll());
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _clampScroll() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels > position.maxScrollExtent) {
      position.jumpTo(position.maxScrollExtent);
    }
  }

  Future<void> _read(int generation) async {
    try {
      final entries = await widget.store.readDay(widget.date);
      if (!mounted || generation != _generation) return;
      setState(() {
        _entries = entries;
        _rebuildProjection();
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget contents;
    if (_loading) {
      contents = const Padding(
        padding: EdgeInsets.only(top: 48),
        child: Center(
          child: CircularProgressIndicator(key: ValueKey('day-review-loading')),
        ),
      );
    } else if (_failed) {
      contents = _DayReviewError(onRetry: _retry);
    } else if (_projection!.isEmpty) {
      contents = const _DayReviewEmpty();
    } else {
      contents = _DayReviewLoaded(
        projection: _projection!,
        scales: widget.scales,
        selectedScaleIds: widget.selectedScaleIds,
        onOpenEntry: widget.openEntryById == null ? null : _openEntry,
      );
    }
    return SingleChildScrollView(
      key: const ValueKey('day-review-scroll'),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Semantics(liveRegion: true, child: contents),
    );
  }
}

class _DayReviewLoaded extends StatelessWidget {
  const _DayReviewLoaded({
    required this.projection,
    required this.scales,
    required this.selectedScaleIds,
    required this.onOpenEntry,
  });

  final DayReviewProjection projection;
  final List<DiaryScale> scales;
  final List<String> selectedScaleIds;
  final Future<void> Function(int id)? onOpenEntry;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final scale in scales) scale.id: scale};
    final selected = [for (final id in selectedScaleIds) ?byId[id]];
    return DayReviewContent(
      key: const ValueKey('day-review-loaded'),
      projection: projection,
      allScales: scales,
      selectedScales: selected,
      onOpenEntry: onOpenEntry,
    );
  }
}

class _DayReviewEmpty extends StatelessWidget {
  const _DayReviewEmpty();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card.outlined(
      key: const ValueKey('day-review-empty'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Icon(
                  Icons.event_note_outlined,
                  size: 28,
                  color: colors.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l.dayReviewEmptyTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              l.dayReviewEmptyText,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayReviewError extends StatelessWidget {
  const _DayReviewError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card.outlined(
      key: const ValueKey('day-review-error'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 32, color: colors.error),
            const SizedBox(height: 8),
            Text(
              l.dayReviewReadError,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              key: const ValueKey('day-review-retry'),
              onPressed: onRetry,
              child: Text(l.retry),
            ),
          ],
        ),
      ),
    );
  }
}
