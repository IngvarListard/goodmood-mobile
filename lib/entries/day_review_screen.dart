import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../l10n/app_localizations.dart';
import 'day_review_data.dart';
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
/// This shell owns date navigation, loading, empty and retry states. The
/// detailed chart, table, timeline and entry routes plug into the loaded page
/// in later slices.
class DayReviewScreen extends StatefulWidget {
  const DayReviewScreen({
    super.key,
    required this.store,
    required this.initialDate,
    this.now,
  });

  final EntryStore store;
  final DateTime initialDate;
  final DateTime Function()? now;

  @override
  State<DayReviewScreen> createState() => _DayReviewScreenState();
}

class _DayReviewScreenState extends State<DayReviewScreen>
    with WidgetsBindingObserver {
  late final PageController _pages;
  late int _pageIndex;
  late int _lastIndex;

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
            Expanded(
              child: PageView.builder(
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
  const _DayReviewPage({super.key, required this.store, required this.date});

  final EntryStore store;
  final DateTime date;

  @override
  State<_DayReviewPage> createState() => _DayReviewPageState();
}

class _DayReviewPageState extends State<_DayReviewPage> {
  int _generation = 0;
  bool _loading = true;
  bool _failed = false;
  DayReviewProjection? _projection;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant _DayReviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date || oldWidget.store != widget.store) {
      _start();
    }
  }

  void _start() {
    final generation = ++_generation;
    _loading = true;
    _failed = false;
    _projection = null;
    unawaited(_read(generation));
  }

  void _retry() => setState(_start);

  Future<void> _read(int generation) async {
    try {
      final projection = await loadDayReview(
        store: widget.store,
        date: widget.date,
        selectedScaleIds: const [],
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _projection = projection;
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
      contents = _DayReviewLoaded(projection: _projection!);
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Semantics(liveRegion: true, child: contents),
    );
  }
}

class _DayReviewLoaded extends StatelessWidget {
  const _DayReviewLoaded({required this.projection});

  final DayReviewProjection projection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final date = MaterialLocalizations.of(context)
        .formatFullDate(projection.date);
    return Card.outlined(
      key: const ValueKey('day-review-loaded'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              date,
              key: const ValueKey('day-review-loaded-date'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              dayReviewEntryCount(context, projection.entryCount),
              key: const ValueKey('day-review-count'),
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
