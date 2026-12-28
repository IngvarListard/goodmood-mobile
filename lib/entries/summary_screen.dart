import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, listEquals;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../l10n/app_localizations.dart';
import '../preferences/preferences_store.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_presentation.dart';
import 'day_review_screen.dart';
import 'entry_repository.dart';
import 'history_summary.dart';

part 'summary_day_table.dart';
part 'summary_window_controls.dart';

typedef _Series = ({
  String id,
  String name,
  Color ink,
  ScaleMarker? marker,
  bool enabled,
});

Color _seriesInk(Color chosen, ColorScheme colors) {
  final surface = colors.surface.computeLuminance();
  var ink = chosen;
  for (var i = 0; i < 8; i++) {
    final luminance = ink.computeLuminance();
    final contrast =
        (math.max(luminance, surface) + .05) /
        (math.min(luminance, surface) + .05);
    if (contrast >= 3) break;
    ink = Color.lerp(ink, colors.onSurface, .22)!;
  }
  return ink;
}

const _stateDefaultColor = 0xff315c39;

_Series _sleepSeries(AppLocalizations l, ColorScheme colors) => (
  id: sleepSeriesId,
  name: l.summarySleep,
  ink: _seriesInk(
    colors.brightness == Brightness.dark
        ? const Color(0xffd4beff)
        : const Color(0xff71539c),
    colors,
  ),
  marker: null,
  enabled: true,
);

String _sleepDuration(AppLocalizations l, int minutes) =>
    l.summarySleepDuration(minutes ~/ 60, '${minutes % 60}'.padLeft(2, '0'));

String? _dayValue(
  AppLocalizations l,
  NumberFormat number,
  _Series series,
  SummaryDay day,
) {
  if (series.id == sleepSeriesId) {
    final minutes = day.sleepMinutes;
    return minutes == null ? null : _sleepDuration(l, minutes);
  }
  final score = day.values[series.id];
  return score == null ? null : number.format(score);
}

_Series _scaleSeries(
  AppLocalizations l,
  ColorScheme colors,
  DiaryScale scale,
) => (
  id: scale.id,
  name: diaryScaleName(l, scale),
  ink: _seriesInk(Color(scale.color), colors),
  marker: scale.marker,
  enabled: scale.isEnabled,
);

/// Серия «Состояние» берётся из строки overall в общих определениях шкал;
/// если строка отсутствует (снимок до миграции), используется вид
/// по умолчанию и локализованное имя.
_Series _stateSeries(
  AppLocalizations l,
  ColorScheme colors,
  List<DiaryScale> scales,
) {
  for (final scale in scales) {
    if (scale.id == summaryScaleId) return _scaleSeries(l, colors, scale);
  }
  return (
    id: summaryScaleId,
    name: l.summaryOverall,
    ink: _seriesInk(const Color(_stateDefaultColor), colors),
    marker: ScaleMarker.circle,
    enabled: true,
  );
}

class SummaryPreview extends StatelessWidget {
  const SummaryPreview({
    super.key,
    required this.store,
    required this.summary,
    required this.retry,
    this.now,
    this.dayReviewScalePreferenceStore,
    this.onReturn,
    this.openEntryById,
  });
  final EntryStore store;
  final Future<HistorySummary> summary;
  final VoidCallback retry;
  final DateTime Function()? now;
  final DayReviewScalePreferenceStore? dayReviewScalePreferenceStore;
  final VoidCallback? onReturn;
  final Future<bool> Function(BuildContext context, int id)? openEntryById;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    Future<void> openSummary() async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SummaryScreen(
            store: store,
            now: now,
            dayReviewScalePreferenceStore: dayReviewScalePreferenceStore,
            openEntryById: openEntryById,
          ),
        ),
      );
      onReturn?.call();
    }

    final colors = Theme.of(context).colorScheme;
    return Card.outlined(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant),
      ),
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      child: FutureBuilder<HistorySummary>(
        future: summary,
        builder: (context, snapshot) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: l.summaryPreview,
              onTap: openSummary,
              child: ExcludeSemantics(
                child: InkWell(
                  onTap: openSummary,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            10,
                            6,
                            8,
                            0,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l.summaryPreview,
                                  style: TextStyle(
                                    color: colors.primary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                color: colors.primary,
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                        if (snapshot.hasData &&
                            snapshot.data!.average(summaryScaleId) != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(9, 8, 9, 4),
                            child: SizedBox(
                              key: const ValueKey('summary-preview-chart'),
                              height: 36,
                              child: CustomPaint(
                                painter: _ChartPainter(
                                  snapshot.data!,
                                  [
                                    _stateSeries(
                                      l,
                                      colors,
                                      snapshot.data!.scales,
                                    ),
                                  ],
                                  surface: colors.surface,
                                  inset: 12,
                                ),
                              ),
                            ),
                          )
                        else if (!snapshot.hasError &&
                            snapshot.connectionState == ConnectionState.done)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                            child: Text(l.summaryNoData),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (snapshot.hasError)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(child: Text(l.summaryError)),
                    TextButton(onPressed: retry, child: Text(l.retry)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SummaryScreen extends StatefulWidget {
  const SummaryScreen({
    super.key,
    required this.store,
    this.now,
    this.dayReviewScalePreferenceStore,
    this.openEntryById,
  });
  final EntryStore store;
  final DateTime Function()? now;
  final DayReviewScalePreferenceStore? dayReviewScalePreferenceStore;

  /// Opens the full entry detail for [id]. Returns true when the underlying
  /// day and summary should be reread (entry changed or no longer available).
  final Future<bool> Function(BuildContext context, int id)? openEntryById;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen>
    with WidgetsBindingObserver {
  final _scroll = ScrollController();
  int _days = 7;
  DateTime? _pinnedEnd;
  late DateTime _today;
  late SummaryWindow _range;
  DateTime? _selectedDate;
  late Future<(HistorySummary, Set<String>)> summary;
  Set<String>? updatedHidden;
  ({String id, bool visible})? failedChange;
  bool savingVisibility = false;

  DateTime _readToday() => DateUtils.dateOnly((widget.now ?? DateTime.now)());

  DateTime get _minimumEnd => _shiftDay(SummaryWindow.earliestDate, _days - 1);

  void _select({required int days, required DateTime end}) {
    setState(() {
      _days = days;
      _pinnedEnd = end == _today ? null : end;
      _load();
    });
  }

  void _step(int direction) {
    final end = _shiftDay(_range.through, direction * _days);
    _select(
      days: _days,
      end: end.isBefore(_minimumEnd)
          ? _minimumEnd
          : end.isAfter(_today)
          ? _today
          : end,
    );
  }

  Future<void> _chooseDuration() async {
    final range = _range;
    final days = await showDialog<int>(
      context: context,
      builder: (_) => _DurationDialog(range: range),
    );
    if (mounted && days != null) _select(days: days, end: range.through);
  }

  Future<void> _chooseEnd() async {
    final range = _range;
    final first = _minimumEnd;
    final today = _today;
    final end = await showDialog<DateTime>(
      context: context,
      builder: (_) =>
          _EndDateDialog(range: range, firstDate: first, today: today),
    );
    if (mounted && end != null) _select(days: _days, end: end);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _readToday() != _today) {
      setState(_load);
    }
  }

  void _load() {
    _today = _readToday();
    if (_pinnedEnd case final end? when !end.isBefore(_today)) {
      _pinnedEnd = null;
    }
    _range = SummaryWindow(days: _days, through: _pinnedEnd ?? _today);
    if (_selectedDate case final date? when _range.indexOf(date) < 0) {
      _selectedDate = null;
    }
    updatedHidden = null;
    _readSummary();
  }

  void _readSummary() {
    final next = (
      widget.store.readSummary(days: _range.days, through: _range.through),
      widget.store.scaleCatalog.readHiddenSeries(),
    ).wait;
    next.ignore();
    summary = next;
  }

  Future<void> _setVisible(String id, bool visible, Set<String> hidden) async {
    if (savingVisibility) return;
    setState(() {
      savingVisibility = true;
      failedChange = null;
    });
    try {
      await widget.store.scaleCatalog.setSeriesVisible(id, visible);
      if (!mounted) return;
      final next = {...(updatedHidden ?? hidden)};
      if (visible) {
        next.remove(id);
      } else {
        next.add(id);
      }
      setState(() {
        updatedHidden = next;
        savingVisibility = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        savingVisibility = false;
        failedChange = (id: id, visible: visible);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.summary),
        titleSpacing: 0,
        toolbarHeight: 48,
        iconTheme: IconThemeData(color: colors.primary),
        actions: [
          if (_range.through.isBefore(_today))
            TextButton(
              key: const ValueKey('summary-today'),
              onPressed: () => _select(days: _days, end: _today),
              child: Text(l.summaryToday),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) =>
              FutureBuilder<(HistorySummary, Set<String>)>(
                future: summary,
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  final fitsRange =
                      data != null &&
                      data.$1.days.length == _range.days &&
                      DateUtils.isSameDay(
                        data.$1.days.last.date,
                        _range.through,
                      );
                  return CustomScrollView(
                    controller: _scroll,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.list(
                          children: [
                            _PeriodBar(
                              window: _range,
                              onChanged: (days) =>
                                  _select(days: days, end: _range.through),
                              onMore: _chooseDuration,
                            ),
                            _DateBar(
                              range: _range,
                              onDate: _chooseEnd,
                              onPrevious: _range.through.isAfter(_minimumEnd)
                                  ? () => _step(-1)
                                  : null,
                              onNext: _range.through.isBefore(_today)
                                  ? () => _step(1)
                                  : null,
                            ),
                            if (snapshot.connectionState !=
                                    ConnectionState.done &&
                                !fitsRange)
                              const Center(child: CircularProgressIndicator())
                            else if (snapshot.hasError)
                              _SummaryError(
                                message: l.summaryError,
                                retry: () => setState(_load),
                              ),
                          ],
                        ),
                      ),
                      if (fitsRange)
                        _results(context, data, constraints.maxWidth - 32),
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                    ],
                  );
                },
              ),
        ),
      ),
    );
  }

  void _selectDay(int index) {
    final date = _range.dateAt(index);
    if (date != (_selectedDate ?? _range.through)) {
      setState(() => _selectedDate = date);
    }
  }

  Future<bool> _openEntry(BuildContext context, int id) async {
    final open = widget.openEntryById;
    if (open == null) return false;
    final changed = await open(context, id);
    if (changed && mounted) setState(_readSummary);
    return changed;
  }

  void _openDay(DateTime date, List<DiaryScale> scales) {
    final range = _range;
    final offset = _scroll.offset;
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => DayReviewScreen(
              store: widget.store,
              initialDate: date,
              now: widget.now,
              scales: scales,
              scalePreferenceStore: widget.dayReviewScalePreferenceStore,
              openEntryById: widget.openEntryById == null ? null : _openEntry,
            ),
          ),
        )
        .then<void>((_) async {
          if (!mounted || !identical(range, _range)) return;
          final read = summary;
          await read;
          if (!mounted || !identical(read, summary)) return;
          // Пока сводка скрыта, клавиатура и новые данные могут менять её разметку.
          final binding = WidgetsBinding.instance;
          binding.addPostFrameCallback((_) {
            if (!mounted || !identical(read, summary) || !_scroll.hasClients) {
              return;
            }
            final position = _scroll.position;
            if (position.isScrollingNotifier.value) return;
            final target = offset
                .clamp(position.minScrollExtent, position.maxScrollExtent)
                .toDouble();
            if (position.pixels != target) position.jumpTo(target);
          });
          binding.ensureVisualUpdate();
        })
        .ignore();
  }

  Widget _results(
    BuildContext context,
    (HistorySummary, Set<String>) result,
    double width,
  ) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final (data, storedHidden) = result;
    final hidden = updatedHidden ?? storedHidden;
    final availableIds = {
      for (final day in data.recordedDays) ...day.values.keys,
    };
    final available = <_Series>[
      if (availableIds.contains(summaryScaleId))
        _stateSeries(l, colors, data.scales),
      for (final scale in data.scales)
        if (scale.id != summaryScaleId && availableIds.contains(scale.id))
          _scaleSeries(l, colors, scale),
      if (data.averageSleepMinutes != null) _sleepSeries(l, colors),
    ];
    final series = [
      for (final item in available)
        if (!hidden.contains(item.id)) item,
    ];
    // Sleep is appended to the legend and is not a diary scale.
    final sleep = series.isNotEmpty && series.last.id == sleepSeriesId
        ? series.last
        : null;
    var peakSleep = 0;
    if (sleep != null) {
      for (final day in data.recordedDays) {
        peakSleep = math.max(peakSleep, day.sleepMinutes ?? 0);
      }
    }
    final selectedIndex = _range.indexOf(_selectedDate ?? _range.through);
    final number = NumberFormat('0.##', l.localeName);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final item in available)
                      _SeriesChip(
                        key: ValueKey('summary-series-${item.id}'),
                        series: item,
                        selected: !hidden.contains(item.id),
                        onChanged: savingVisibility
                            ? null
                            : (value) => unawaited(
                                _setVisible(item.id, value, hidden),
                              ),
                      ),
                  ],
                ),
                if (failedChange case final change?)
                  _SummaryError(
                    message: l.summaryVisibilityError,
                    retry: () => unawaited(
                      _setVisible(change.id, change.visible, hidden),
                    ),
                  ),
                if (series.isEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      available.isEmpty ? l.summaryEmpty : l.summarySelect,
                    ),
                  )
                else ...[
                  _Chart(
                    data: data,
                    series: series,
                    sleep: sleep,
                    peakSleep: peakSleep,
                    selectedIndex: selectedIndex,
                    onSelect: _selectDay,
                  ),
                  const SizedBox(height: 8),
                  _SelectedDay(
                    day: data.days[selectedIndex],
                    series: series,
                    number: number,
                  ),
                  const SizedBox(height: 10),
                  Semantics(
                    header: true,
                    child: Text(
                      l.summaryAverage,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      for (final item in series)
                        _average(context, l, number, item, data),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      _daysHeading(data, l),
                      style: TextStyle(
                        color: colors.onPrimaryContainer,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
          _DayTable(
            data: data,
            series: series,
            width: width,
            peakSleep: peakSleep,
            selectedIndex: selectedIndex,
            onOpenDay: (date) => _openDay(date, data.scales),
          ),
          if (series.isNotEmpty &&
              (data.recordedDays.length != data.days.length ||
                  data.recordedDays.any(
                    (day) => series.any(
                      (item) => item.id == sleepSeriesId
                          ? day.sleepMinutes == null
                          : !day.values.containsKey(item.id),
                    ),
                  )))
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '— ${l.summaryNoData.toLowerCase()}',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 10,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Widget _average(
  BuildContext context,
  AppLocalizations l,
  NumberFormat number,
  _Series item,
  HistorySummary data,
) {
  final display = item.id == sleepSeriesId
      ? _sleepDuration(l, data.averageSleepMinutes!)
      : number.format(data.average(item.id)!);
  return Text(
    '${item.name}: $display',
    key: ValueKey('summary-average-${item.id}'),
    style: TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 10,
    ),
  );
}

class _SelectedDay extends StatelessWidget {
  const _SelectedDay({
    required this.day,
    required this.series,
    required this.number,
  });

  final SummaryDay day;
  final List<_Series> series;
  final NumberFormat number;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      key: const ValueKey('summary-selected-day'),
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l.summarySelectedDay(
                    DateFormat.yMMMd(l.localeName).format(day.date),
                  ),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [for (final item in series) _value(context, l, item)],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _value(BuildContext context, AppLocalizations l, _Series item) {
    final value = _dayValue(l, number, item, day);
    final style = Theme.of(context).textTheme.bodySmall;
    final key = ValueKey('summary-selected-value-${item.id}');
    if (item.id == sleepSeriesId) {
      return Text(
        '${item.name}: ${value ?? '—'}',
        key: key,
        semanticsLabel: '${item.name}: ${value ?? l.summaryNoData}',
        style: style,
      );
    }
    return Semantics(
      key: key,
      label: '${item.name}: ${value ?? l.summaryNoData}',
      excludeSemantics: true,
      child: Wrap(
        spacing: 4,
        children: [
          Text('${item.name}:', style: style),
          Text(value ?? '—', style: style),
        ],
      ),
    );
  }
}

String _daysHeading(HistorySummary data, AppLocalizations l) {
  final firstDate = data.days.first.date;
  final lastDate = data.days.last.date;
  final month = firstDate.year == lastDate.year
      ? DateFormat('LLLL', l.localeName)
      : DateFormat.yMMMM(l.localeName);
  final first = month.format(firstDate);
  final last = month.format(lastDate);
  return '${l.summaryDays} · ${first == last ? last : '$first – $last'}';
}

class _SummaryError extends StatelessWidget {
  const _SummaryError({required this.message, required this.retry});

  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Semantics(liveRegion: true, child: Text(message)),
      TextButton(
        onPressed: retry,
        child: Text(AppLocalizations.of(context)!.retry),
      ),
    ],
  );
}

class _SeriesChip extends StatelessWidget {
  const _SeriesChip({
    super.key,
    required this.series,
    required this.selected,
    required this.onChanged,
  });

  final _Series series;
  final bool selected;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = series.ink;
    return FilterChip(
      label: Text(
        series.enabled
            ? series.name
            : AppLocalizations.of(context)!.entryDisabledScale(series.name),
      ),
      labelStyle: TextStyle(
        color: selected
            ? Color.lerp(ink, colors.onSurface, .68)
            : colors.onSurfaceVariant,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      avatar: switch (series.marker) {
        final marker? => DiaryScaleMarker(
          marker: marker,
          color: ink.toARGB32(),
          size: 14,
        ),
        null => Center(
          child: Container(
            width: 7,
            height: 12,
            decoration: BoxDecoration(
              color: ink,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(2),
              ),
            ),
          ),
        ),
      },
      selected: selected,
      selectedColor: Color.alphaBlend(
        ink.withValues(alpha: .15),
        colors.surface,
      ),
      backgroundColor: colors.surface,
      side: selected
          ? BorderSide(color: ink, width: 1.5)
          : BorderSide(color: colors.outlineVariant),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      labelPadding: const EdgeInsetsDirectional.only(start: 7),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      showCheckmark: false,
      onSelected: onChanged,
    );
  }
}

double _plotX(double width, double inset, int i, int length) {
  final margin = math.min(inset, width / 2);
  return length == 1
      ? width / 2
      : margin + i * (width - 2 * margin) / (length - 1);
}

int _tickCount(int days, double width, double labelWidth) =>
    math.min(days > 7 ? 5 : days, math.max(2, (width / labelWidth).floor()));

class _Chart extends StatelessWidget {
  const _Chart({
    required this.data,
    required this.series,
    required this.sleep,
    required this.peakSleep,
    required this.selectedIndex,
    required this.onSelect,
  });

  final HistorySummary data;
  final List<_Series> series;
  final _Series? sleep;
  final int peakSleep;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final days = data.days;
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final labelHeight = textScaler.scale(10) * 1.2;
    final labelWidth = textScaler.scale(10) * 1.6;
    final maximum = math.max(10, ((peakSleep + 119) ~/ 120) * 2);
    final half = maximum ~/ 2;
    final intervals = math.min(6, half);
    final ticks = [
      for (var i = 0; i <= intervals; i++)
        2 * ((intervals - i) * half / intervals).round(),
    ];
    final gutter = math.max(
      labelWidth + 3,
      textScaler.scale(10) * ('$maximum'.length * .7) + 8,
    );
    // Tick values stay even on large scales; fit the closest pair of labels.
    final minimumTickGap = 2 * (half ~/ intervals);
    final plotHeight = math.max(102.0, labelHeight * maximum / minimumTickGap);
    final inset = math.max(14.0, labelWidth / 2);
    final tickWidth = days.length > 7 ? textScaler.scale(10) * 5 : labelWidth;
    final dateFormat = DateFormat.MMMd(l.localeName);
    final style = TextStyle(color: colors.onSurface, fontSize: 10, height: 1.2);
    final legend = sleep == null
        ? null
        : series.length == 1
        ? l.summarySleepOnlyLegend
        : l.summarySleepMixedLegend;
    final seriesNames = series.map((item) => item.name).join(', ');
    final fullDate = DateFormat.yMMMd(l.localeName);
    String dateDescription(int index) =>
        l.summarySelectedDay(fullDate.format(days[index].date));
    final canDecrease = selectedIndex > 0;
    final canIncrease = selectedIndex + 1 < days.length;
    return Column(
      children: [
        SizedBox(
          height: plotHeight + labelHeight,
          child: Row(
            children: [
              SizedBox(
                width: gutter,
                child: Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ExcludeSemantics(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final n in ticks)
                          Positioned(
                            top: plotHeight * (1 - n / maximum),
                            right: 0,
                            child: SizedBox(
                              height: labelHeight,
                              child: Text(
                                '$n',
                                key: n == maximum
                                    ? const ValueKey('summary-axis-max')
                                    : null,
                                style: style,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: labelHeight / 2),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final margin = math.min(inset, width / 2);
                      final span = width - 2 * margin;
                      void selectFromPlot(TapUpDetails details) {
                        if (span <= 0) return;
                        final fraction =
                            ((details.localPosition.dx - margin) / span).clamp(
                              0.0,
                              1.0,
                            );
                        onSelect((fraction * (days.length - 1)).round());
                      }

                      return Semantics(
                        image: true,
                        label:
                            '$seriesNames. ${l.summaryAxisRange(maximum)}'
                            '${legend == null ? '' : ' $legend'}',
                        value: dateDescription(selectedIndex),
                        decreasedValue: canDecrease
                            ? dateDescription(selectedIndex - 1)
                            : null,
                        onDecrease: canDecrease
                            ? () => onSelect(selectedIndex - 1)
                            : null,
                        increasedValue: canIncrease
                            ? dateDescription(selectedIndex + 1)
                            : null,
                        onIncrease: canIncrease
                            ? () => onSelect(selectedIndex + 1)
                            : null,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTapUp: selectFromPlot,
                          child: CustomPaint(
                            key: const ValueKey('summary-chart'),
                            size: Size.infinite,
                            painter: _ChartPainter(
                              data,
                              series,
                              surface: colors.surface,
                              grid: colors.outlineVariant,
                              inset: inset,
                              tickWidth: tickWidth,
                              axisMaximum: maximum,
                              axisTicks: ticks,
                              sleepInk: sleep?.ink,
                              selectedIndex: selectedIndex,
                              selectionInk: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.only(left: gutter, top: 1),
          child: SizedBox(
            height: labelHeight,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final count = _tickCount(days.length, width, tickWidth);
                final labelWidth = math.min(tickWidth, width);
                Widget label(int i) {
                  final day = days[i].date;
                  final shortDate = dateFormat.format(day);
                  return Positioned(
                    left:
                        (_plotX(width, inset, i, days.length) - labelWidth / 2)
                            .clamp(0.0, width - labelWidth)
                            .toDouble(),
                    width: labelWidth,
                    child: Text(
                      days.length > 7 ? shortDate : '${day.day}',
                      semanticsLabel: shortDate,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: style,
                    ),
                  );
                }

                return Stack(
                  children: [
                    for (var i = 0; i < count; i++)
                      label(i * (days.length - 1) ~/ math.max(1, count - 1)),
                  ],
                );
              },
            ),
          ),
        ),
        if (legend != null)
          ExcludeSemantics(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                legend,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ),
          ),
      ],
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(
    this.data,
    this.series, {
    required this.surface,
    required this.inset,
    this.grid,
    this.tickWidth = 1,
    this.axisMaximum = 10,
    this.axisTicks = const [],
    this.sleepInk,
    this.selectedIndex,
    this.selectionInk,
  });
  final HistorySummary data;
  final List<_Series> series;
  final Color surface;
  final double inset;
  final double tickWidth;
  final Color? grid;
  final int axisMaximum;
  final List<int> axisTicks;
  final Color? sleepInk;
  final int? selectedIndex;
  final Color? selectionInk;

  @override
  void paint(Canvas canvas, Size size) {
    if (grid case final gridColor?) {
      final paint = Paint()
        ..color = gridColor
        ..strokeWidth = .65;
      for (final n in axisTicks) {
        final y = size.height * (1 - n / axisMaximum);
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
      canvas.drawLine(Offset.zero, Offset(0, size.height), paint);
      final ticks = _tickCount(data.days.length, size.width, tickWidth);
      for (var tick = 0; tick < ticks; tick++) {
        final i = tick * (data.days.length - 1) ~/ math.max(1, ticks - 1);
        final x = _plotX(size.width, inset, i, data.days.length);
        canvas.drawLine(
          Offset(x, size.height),
          Offset(x, size.height + 3),
          paint,
        );
      }
    }
    if (selectedIndex case final index?) {
      final x = _plotX(size.width, inset, index, data.days.length);
      final guide = Paint()
        ..color = selectionInk!.withValues(alpha: .65)
        ..strokeWidth = 1;
      for (var y = 0.0; y < size.height; y += 6) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, math.min(y + 3, size.height)),
          guide,
        );
      }
    }
    final fill = Paint()..color = surface;
    final paint = Paint()
      ..strokeWidth = grid == null ? 1.6 : 1.45
      ..style = PaintingStyle.stroke;
    final radius = grid == null ? 2.35 : 2.6;
    if (data.days.isEmpty) return;
    final window = SummaryWindow(
      days: data.days.length,
      through: data.days.last.date,
    );
    if (sleepInk case final ink?) {
      final barWidth = math.min(
        series.length == 1 ? 28.0 : 18.0,
        math.max(1.0, size.width * .6 / window.days),
      );
      final barFill = Paint()..color = ink.withValues(alpha: .38);
      final outline = Paint()
        ..color = ink
        ..style = PaintingStyle.stroke;
      for (final day in data.recordedDays) {
        final minutes = day.sleepMinutes;
        if (minutes == null) continue;
        final index = window.indexOf(day.date);
        final x = _plotX(size.width, inset, index, window.days);
        final selected = index == selectedIndex;
        if (minutes == 0) {
          outline.strokeWidth = selected ? 2 : 1;
          canvas.drawLine(
            Offset(x - barWidth / 2, size.height),
            Offset(x + barWidth / 2, size.height),
            outline,
          );
        } else {
          final height = math.max(
            1.0,
            size.height * (minutes / 60) / axisMaximum,
          );
          final rect = Rect.fromLTWH(
            x - barWidth / 2,
            size.height - height,
            barWidth,
            height,
          );
          canvas.drawRect(rect, barFill);
          outline.strokeWidth = selected ? 1.4 : .65;
          canvas.drawRect(rect, outline);
        }
      }
    }

    for (final item in series) {
      final marker = item.marker;
      if (marker == null) continue;
      paint.color = item.ink;
      Offset? previous;
      var previousIndex = -2;
      for (final day in data.recordedDays) {
        final value = day.values[item.id];
        if (value == null) continue;
        final i = window.indexOf(day.date);
        final point = Offset(
          _plotX(size.width, inset, i, window.days),
          size.height * (1 - value / axisMaximum),
        );
        if (previous case final markerPoint?) {
          if (i == previousIndex + 1) {
            canvas.drawLine(markerPoint, point, paint);
          }
          _drawMarker(canvas, markerPoint, marker, paint, radius, fill);
        }
        previous = point;
        previousIndex = i;
      }
      if (previous case final markerPoint?) {
        _drawMarker(canvas, markerPoint, marker, paint, radius, fill);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.inset != inset ||
      oldDelegate.tickWidth != tickWidth ||
      oldDelegate.grid != grid ||
      oldDelegate.surface != surface ||
      oldDelegate.axisMaximum != axisMaximum ||
      !listEquals(oldDelegate.axisTicks, axisTicks) ||
      oldDelegate.sleepInk != sleepInk ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.selectionInk != selectionInk ||
      !listEquals(oldDelegate.series, series);
}

void _drawMarker(
  Canvas canvas,
  Offset p,
  ScaleMarker marker,
  Paint paint,
  double r, [
  Paint? fill,
]) {
  switch (marker) {
    case ScaleMarker.circle:
      if (fill != null) canvas.drawCircle(p, r, fill);
      canvas.drawCircle(p, r, paint);
    case ScaleMarker.square:
      final rect = Rect.fromCenter(center: p, width: r * 2, height: r * 2);
      if (fill != null) canvas.drawRect(rect, fill);
      canvas.drawRect(rect, paint);
    case ScaleMarker.triangle:
    case ScaleMarker.diamond:
      final bottom = marker == ScaleMarker.triangle ? r : 0.0;
      final path = Path()
        ..moveTo(p.dx, p.dy - r)
        ..lineTo(p.dx + r, p.dy + bottom);
      if (marker == ScaleMarker.diamond) path.lineTo(p.dx, p.dy + r);
      path.lineTo(p.dx - r, p.dy + bottom);
      path.close();
      if (fill != null) canvas.drawPath(path, fill);
      canvas.drawPath(path, paint);
  }
}
