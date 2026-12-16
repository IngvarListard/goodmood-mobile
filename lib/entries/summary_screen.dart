import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/foundation.dart' show listEquals;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_presentation.dart';
import 'entry_repository.dart';
import 'history_summary.dart';
import 'state_period.dart';
import 'periods_screen.dart';

part 'summary_day_table.dart';
part 'summary_window_controls.dart';

typedef _Series = ({
  String id,
  String name,
  Color ink,
  ScaleMarker marker,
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
    this.onReturn,
  });
  final EntryStore store;
  final Future<HistorySummary> summary;
  final VoidCallback retry;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    Future<void> openSummary() async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SummaryScreen(
            store: store,
            periodStore: store is PeriodStore ? store as PeriodStore : null,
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
    this.periodStore,
    this.now,
  });
  final EntryStore store;
  final PeriodStore? periodStore;
  final DateTime Function()? now;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen>
    with WidgetsBindingObserver {
  int _days = 7;
  DateTime? _pinnedEnd;
  late DateTime _today;
  late SummaryWindow _range;
  late Future<(HistorySummary, Set<String>)> summary;
  Set<String>? updatedHidden;
  ({String id, bool visible})? failedChange;
  bool savingVisibility = false;
  Future<List<StatePeriod>>? periods;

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

  void _loadPeriods() {
    final next = widget.periodStore?.readPeriods();
    next?.ignore();
    periods = next;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _loadPeriods();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
    updatedHidden = null;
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
                builder: (context, snapshot) => CustomScrollView(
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
                          if (widget.periodStore != null)
                            TextButton.icon(
                              onPressed: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => PeriodsScreen(
                                      store: widget.periodStore!,
                                    ),
                                  ),
                                );
                                if (mounted) {
                                  setState(() {
                                    _loadPeriods();
                                    if (_readToday() != _today) _load();
                                  });
                                }
                              },
                              icon: const Icon(Icons.date_range),
                              label: Text(l.periods),
                            ),
                          if (snapshot.connectionState != ConnectionState.done)
                            const Center(child: CircularProgressIndicator())
                          else if (snapshot.hasError)
                            _SummaryError(
                              message: l.summaryError,
                              retry: () => setState(_load),
                            ),
                        ],
                      ),
                    ),
                    if (snapshot.connectionState == ConnectionState.done &&
                        snapshot.hasData)
                      _results(
                        context,
                        snapshot.requireData,
                        constraints.maxWidth - 32,
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  ],
                ),
              ),
        ),
      ),
    );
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
    ];
    final series = [
      for (final item in available)
        if (!hidden.contains(item.id)) item,
    ];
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
                if (series.isNotEmpty) _Chart(data: data, series: series),
                if (widget.periodStore != null)
                  FutureBuilder<List<StatePeriod>>(
                    future: periods,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return _SummaryError(
                          message: l.periodsReadError,
                          retry: () => setState(_loadPeriods),
                        );
                      }
                      return PeriodBands(
                        periods: snapshot.requireData,
                        days: _SummaryDates(data.days),
                      );
                    },
                  ),
                if (series.isEmpty)
                  Text(available.isEmpty ? l.summaryEmpty : l.summarySelect)
                else ...[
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
              ],
            ),
          ),
          if (series.isNotEmpty) ...[
            _DayTable(data: data, series: series, width: width),
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.recordedDays.length != data.days.length ||
                      data.recordedDays.any(
                        (day) => series.any(
                          (item) => !day.values.containsKey(item.id),
                        ),
                      )) ...[
                    const SizedBox(height: 6),
                    Text(
                      '— ${l.summaryNoData.toLowerCase()}',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 10,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    l.summaryAverage,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      for (final item in series)
                        Text(
                          '${item.name}: ${number.format(data.average(item.id)!)}',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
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
      Text(message),
      TextButton(
        onPressed: retry,
        child: Text(AppLocalizations.of(context)!.retry),
      ),
    ],
  );
}

// PeriodBands addresses only the ends and length. Keep its axis indexed without
// materializing dates for days with no entries.
class _SummaryDates extends ListBase<DateTime> {
  _SummaryDates(this._days);

  final List<SummaryDay> _days;

  @override
  int get length => _days.length;

  @override
  set length(int value) =>
      throw UnsupportedError('Summary dates are read-only');

  @override
  void operator []=(int index, DateTime value) =>
      throw UnsupportedError('Summary dates are read-only');

  @override
  DateTime operator [](int index) => _days[index].date;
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
      avatar: DiaryScaleMarker(
        marker: series.marker,
        color: ink.toARGB32(),
        size: 14,
      ),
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

double _plotX(double width, double inset, int i, int length) =>
    length == 1 ? width / 2 : inset + i * (width - 2 * inset) / (length - 1);

int _tickCount(int days, double width, double labelWidth) =>
    math.min(days > 7 ? 5 : days, math.max(2, (width / labelWidth).floor()));

class _Chart extends StatelessWidget {
  const _Chart({required this.data, required this.series});
  final HistorySummary data;
  final List<_Series> series;

  @override
  Widget build(BuildContext context) {
    final days = data.days;
    final colors = Theme.of(context).colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final labelHeight = textScaler.scale(10) * 1.2;
    final labelWidth = textScaler.scale(10) * 1.6;
    final gutter = labelWidth + 3;
    final inset = math.max(13.0, labelWidth / 2);
    final tickWidth = days.length > 7 ? textScaler.scale(10) * 5 : labelWidth;
    final dateFormat = DateFormat.MMMd(
      AppLocalizations.of(context)!.localeName,
    );
    final style = TextStyle(color: colors.onSurface, fontSize: 10, height: 1.2);
    return Column(
      children: [
        SizedBox(
          height: math.max(102.0, labelHeight * 5) + labelHeight,
          child: Row(
            children: [
              SizedBox(
                width: gutter,
                child: Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final n in [10, 8, 6, 4, 2, 0])
                        SizedBox(
                          height: labelHeight,
                          child: Text('$n', style: style),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: labelHeight / 2),
                  child: Semantics(
                    image: true,
                    label: series.map((item) => item.name).join(', '),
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
                      ),
                    ),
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
  });
  final HistorySummary data;
  final List<_Series> series;
  final Color surface;
  final double inset;
  final double tickWidth;
  final Color? grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (grid case final gridColor?) {
      final paint = Paint()
        ..color = gridColor
        ..strokeWidth = .65;
      for (var i = 0; i <= 5; i++) {
        final y = size.height * i / 5;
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
    for (final item in series) {
      paint.color = item.ink;
      Offset? previous;
      var previousIndex = -2;
      for (final day in data.recordedDays) {
        final value = day.values[item.id];
        if (value == null) continue;
        final i = window.indexOf(day.date);
        final point = Offset(
          _plotX(size.width, inset, i, window.days),
          size.height * (1 - value / 10),
        );
        if (previous case final markerPoint?) {
          if (i == previousIndex + 1) {
            canvas.drawLine(markerPoint, point, paint);
          }
          _drawMarker(canvas, markerPoint, item.marker, paint, radius, fill);
        }
        previous = point;
        previousIndex = i;
      }
      if (previous case final markerPoint?) {
        _drawMarker(canvas, markerPoint, item.marker, paint, radius, fill);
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
