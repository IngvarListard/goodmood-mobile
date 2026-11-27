import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'entry_repository.dart';
import 'history_summary.dart';
import 'state_period.dart';
import 'periods_screen.dart';

String _axisName(AppLocalizations l, SummaryAxis axis) => switch (axis) {
  SummaryAxis.mood => l.mood,
  SummaryAxis.energy => l.energy,
  SummaryAxis.anxiety => l.anxiety,
  SummaryAxis.focus => l.focus,
  SummaryAxis.aggression => l.aggression,
};

Color _axisColor(BuildContext context, SummaryAxis axis) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return (dark
      ? const [
          Color(0xffb5d59a),
          Color(0xffffba80),
          Color(0xff80d4c5),
          Color(0xffd3b0ff),
          Color(0xffffa9a9),
        ]
      : const [
          Color(0xff154d20),
          Color(0xffa9510e),
          Color(0xff0a746a),
          Color(0xff7239a1),
          Color(0xffa83138),
        ])[axis.index];
}

Color _axisWash(ThemeData theme, SummaryAxis axis, Color ink) =>
    theme.brightness == Brightness.dark
    ? Color.alphaBlend(ink.withValues(alpha: .18), theme.colorScheme.surface)
    : const [
        Color(0xffe3e7d2),
        Color(0xfffbe1ce),
        Color(0xffdce8df),
        Color(0xffe9dff4),
        Color(0xfff2dfda),
      ][axis.index];

String _number(double value) {
  final text = value.toString();
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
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
                            snapshot.data!.days.any(
                              (day) => day.values.containsKey(SummaryAxis.mood),
                            ))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(9, 8, 9, 4),
                            child: SizedBox(
                              key: const ValueKey('summary-preview-chart'),
                              height: 36,
                              child: CustomPaint(
                                painter: _ChartPainter(
                                  snapshot.data!,
                                  {
                                    SummaryAxis.mood: _axisColor(
                                      context,
                                      SummaryAxis.mood,
                                    ),
                                  },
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
  const SummaryScreen({super.key, required this.store, this.periodStore});
  final EntryStore store;
  final PeriodStore? periodStore;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  int window = 7;
  final selected = SummaryAxis.values.toSet();
  late Future<HistorySummary> summary;
  Future<List<StatePeriod>>? periods;

  void _loadPeriods() {
    if (widget.periodStore != null) periods = widget.periodStore!.readPeriods();
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadPeriods();
  }

  void _load() {
    summary = widget.store.readSummary(days: window, through: DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.summary),
        titleSpacing: 0,
        toolbarHeight: 48,
        iconTheme: IconThemeData(color: colors.primary),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            _PeriodBar(
              window: window,
              onChanged: (days) => setState(() {
                window = days;
                _load();
              }),
            ),
            if (widget.periodStore != null)
              TextButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PeriodsScreen(store: widget.periodStore!),
                    ),
                  );
                  if (mounted) setState(_loadPeriods);
                },
                icon: const Icon(Icons.date_range),
                label: Text(l.periods),
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final axis in SummaryAxis.values)
                  _AxisChip(
                    axis: axis,
                    selected: selected.contains(axis),
                    onChanged: (value) => setState(() {
                      if (value) {
                        selected.add(axis);
                      } else {
                        selected.remove(axis);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            FutureBuilder<HistorySummary>(
              future: summary,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Column(
                    children: [
                      Text(l.summaryError),
                      TextButton(
                        onPressed: () => setState(_load),
                        child: Text(l.retry),
                      ),
                    ],
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (selected.isEmpty && widget.periodStore == null) {
                  return Text(l.summarySelect);
                }
                final data = snapshot.data!;
                final axes = SummaryAxis.values
                    .where(selected.contains)
                    .toList();
                final hasScores = data.days.any(
                  (day) => axes.any(day.values.containsKey),
                );
                if (!hasScores && widget.periodStore == null) {
                  return Text(
                    selected.isEmpty ? l.summarySelect : l.summaryEmpty,
                  );
                }
                final month = DateFormat('LLLL', l.localeName);
                final first = month.format(data.days.first.date);
                final last = month.format(data.days.last.date);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Chart(data: data, axes: axes),
                    if (widget.periodStore != null)
                      FutureBuilder<List<StatePeriod>>(
                        future: periods,
                        builder: (context, periodSnapshot) {
                          if (periodSnapshot.hasError) {
                            return Column(
                              children: [
                                Text(l.periodsReadError),
                                TextButton(
                                  onPressed: () => setState(_loadPeriods),
                                  child: Text(l.retry),
                                ),
                              ],
                            );
                          }
                          if (!periodSnapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          return PeriodBands(
                            periods: periodSnapshot.data!,
                            days: data.days.map((day) => day.date).toList(),
                          );
                        },
                      ),
                    if (!hasScores)
                      Text(selected.isEmpty ? l.summarySelect : l.summaryEmpty),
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
                          '${l.summaryDays} · ${first == last ? last : '$first – $last'}',
                          style: TextStyle(
                            color: colors.onPrimaryContainer,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _DayTable(data: data, axes: axes),
                    if (data.days.any(
                      (day) =>
                          axes.any((axis) => !day.values.containsKey(axis)),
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
                        for (final axis in axes)
                          Text(
                            '${_axisName(l, axis)}: ${_averageText(data.average(axis), l)}',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

String _averageText(double? average, AppLocalizations l) =>
    average == null ? l.summaryNoData : _number(average);

class _PeriodBar extends StatelessWidget {
  const _PeriodBar({required this.window, required this.onChanged});

  final int window;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final green = theme.brightness == Brightness.light
        ? const Color(0xff285631)
        : colors.primary;
    const radius = BorderRadius.all(Radius.circular(7));
    final height = math.max(
      25.0,
      MediaQuery.textScalerOf(context).scale(12) * 1.2 + 6,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: double.infinity,
            height: height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                color: Color.lerp(colors.surface, colors.outlineVariant, .24),
                border: Border.all(color: colors.outlineVariant),
              ),
            ),
          ),
          Row(
            children: [
              for (final days in [3, 7, 30])
                Expanded(
                  child: Semantics(
                    selected: days == window,
                    child: TextButton(
                      onPressed: () => onChanged(days),
                      style: TextButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.padded,
                        visualDensity: VisualDensity.standard,
                        minimumSize: Size(48, height),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 3,
                        ),
                        backgroundColor: days == window
                            ? green
                            : Colors.transparent,
                        foregroundColor: days == window
                            ? colors.onPrimary
                            : colors.onSurfaceVariant,
                        shape: const RoundedRectangleBorder(
                          borderRadius: radius,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (days == window) ...[
                            const Icon(Icons.check, size: 13),
                            const SizedBox(width: 5),
                          ],
                          Flexible(
                            child: Text(
                              l.summaryWindow(days),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AxisChip extends StatelessWidget {
  const _AxisChip({
    required this.axis,
    required this.selected,
    required this.onChanged,
  });

  final SummaryAxis axis;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = _axisName(l, axis);
    final ink = _axisColor(context, axis);
    final wash = _axisWash(theme, axis, ink);
    final chip = FilterChip(
      label: Text(name),
      labelStyle: TextStyle(
        color: selected
            ? Color.lerp(ink, colors.onSurface, .68)
            : colors.onSurfaceVariant,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      avatar: CustomPaint(painter: _MarkerPainter(axis, ink)),
      avatarBoxConstraints: const BoxConstraints.tightFor(
        width: 11,
        height: 11,
      ),
      selected: selected,
      selectedColor: wash,
      backgroundColor: colors.surface,
      side: selected
          ? BorderSide.none
          : BorderSide(color: colors.outlineVariant),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      labelPadding: const EdgeInsetsDirectional.only(start: 7),
      visualDensity: const VisualDensity(vertical: -4),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      showCheckmark: false,
      onSelected: onChanged,
    );
    void toggle() => onChanged(!selected);
    // Область нажатия остаётся 48 dp, даже если плашка меньше.
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      onTap: toggle,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: toggle,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ExcludeSemantics(child: chip),
          ),
        ),
      ),
    );
  }
}

double _plotX(double width, double inset, int i, int length) =>
    length == 1 ? width / 2 : inset + i * (width - 2 * inset) / (length - 1);

class _Chart extends StatelessWidget {
  const _Chart({required this.data, required this.axes});
  final HistorySummary data;
  final List<SummaryAxis> axes;

  @override
  Widget build(BuildContext context) {
    final days = data.days;
    final colors = Theme.of(context).colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final labelHeight = textScaler.scale(10) * 1.2;
    final labelWidth = textScaler.scale(10) * 1.6;
    final gutter = labelWidth + 3;
    final inset = math.max(13.0, labelWidth / 2);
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
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _ChartPainter(
                      data,
                      {
                        for (final axis in axes)
                          axis: _axisColor(context, axis),
                      },
                      surface: colors.surface,
                      grid: colors.outlineVariant,
                      inset: inset,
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
                final spread = math.max(0.0, width - 2 * inset);
                final count = math.min(
                  days.length > 7 ? 5 : days.length,
                  math.max(2, (spread / labelWidth).floor() + 1),
                );
                Widget label(int i) {
                  final day = days[i].date;
                  return Positioned(
                    left: _plotX(width, inset, i, days.length) - labelWidth / 2,
                    width: labelWidth,
                    child: Text(
                      '${day.day}',
                      semanticsLabel: dateFormat.format(day),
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
    this.colors, {
    required this.surface,
    required this.inset,
    this.grid,
  });
  final HistorySummary data;
  final Map<SummaryAxis, Color> colors;
  final Color surface;
  final double inset;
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
      for (var i = 0; i < data.days.length; i++) {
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
    for (final MapEntry(key: axis, value: color) in colors.entries) {
      final points = <Offset>[];
      paint.color = color;
      Offset? previous;
      for (var i = 0; i < data.days.length; i++) {
        final value = data.days[i].values[axis];
        if (value == null) {
          previous = null;
          continue;
        }
        final point = Offset(
          _plotX(size.width, inset, i, data.days.length),
          size.height * (1 - value / 10),
        );
        if (previous != null) canvas.drawLine(previous, point, paint);
        points.add(point);
        previous = point;
      }
      for (final point in points) {
        _drawMarker(
          canvas,
          point,
          axis,
          paint,
          grid == null ? 2.35 : 2.6,
          fill,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.inset != inset ||
      oldDelegate.grid != grid ||
      oldDelegate.surface != surface ||
      !mapEquals(oldDelegate.colors, colors);
}

void _drawMarker(
  Canvas canvas,
  Offset p,
  SummaryAxis axis,
  Paint paint,
  double r, [
  Paint? fill,
]) {
  switch (axis) {
    case SummaryAxis.mood:
      if (fill != null) canvas.drawCircle(p, r, fill);
      canvas.drawCircle(p, r, paint);
    case SummaryAxis.energy:
      final rect = Rect.fromCenter(center: p, width: r * 2, height: r * 2);
      if (fill != null) canvas.drawRect(rect, fill);
      canvas.drawRect(rect, paint);
    case SummaryAxis.aggression:
      if (fill != null) canvas.drawCircle(p, r + .5, fill);
      canvas.drawLine(p + Offset(-r, 0), p + Offset(r, 0), paint);
      canvas.drawLine(p + Offset(0, -r), p + Offset(0, r), paint);
    case SummaryAxis.anxiety:
    case SummaryAxis.focus:
      final bottom = axis == SummaryAxis.anxiety ? r : 0.0;
      final path = Path()
        ..moveTo(p.dx, p.dy - r)
        ..lineTo(p.dx + r, p.dy + bottom);
      if (axis == SummaryAxis.focus) path.lineTo(p.dx, p.dy + r);
      path.lineTo(p.dx - r, p.dy + bottom);
      path.close();
      if (fill != null) canvas.drawPath(path, fill);
      canvas.drawPath(path, paint);
  }
}

class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.axis, this.color);
  final SummaryAxis axis;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => _drawMarker(
    canvas,
    size.center(Offset.zero),
    axis,
    Paint()
      ..color = color
      ..strokeWidth = 1.45
      ..style = PaintingStyle.stroke,
    3.4,
  );
  @override
  bool shouldRepaint(covariant _MarkerPainter oldDelegate) =>
      oldDelegate.axis != axis || oldDelegate.color != color;
}

String _axisHeading(SummaryAxis axis, bool russian) => (russian
    ? const ['Настр.', 'Энерг.', 'Трев.', 'Фокус', 'Агрес.']
    : const ['Mood', 'Eng.', 'Anx.', 'Foc.', 'Agg.'])[axis.index];

class _DayTable extends StatelessWidget {
  const _DayTable({required this.data, required this.axes});
  final HistorySummary data;
  final List<SummaryAxis> axes;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context);
    final russian = locale.languageCode == 'ru';
    final days = data.days.reversed.toList();
    final dateFormat = DateFormat.MMMd(l.localeName);
    final fullDates = [for (final day in days) dateFormat.format(day.date)];
    final compactDates =
        days.length <= 7 || days.first.date.month == days.last.date.month;
    final headings = [
      russian ? 'День' : l.date,
      for (final axis in axes) _axisHeading(axis, russian),
    ];
    final names = [l.date, for (final axis in axes) _axisName(l, axis)];
    final columns = [
      compactDates ? [for (final day in days) '${day.date.day}'] : fullDates,
      for (final axis in axes)
        [
          for (final day in days)
            if (day.values[axis] case final value?) _number(value) else '—',
        ],
    ];
    final colors = Theme.of(context).colorScheme;
    final stripe = Color.lerp(colors.surface, colors.outlineVariant, .24)!;
    final headerColor = Color.lerp(colors.surface, colors.outlineVariant, .34)!;
    final digits = TextStyle(
      color: colors.onSurface,
      fontSize: 10.5,
      height: 1.2,
    );
    final bold = digits.copyWith(fontWeight: FontWeight.w700);
    final scaler = MediaQuery.textScalerOf(context);
    final rowHeight = math.max(18.0, scaler.scale(10.5) * 1.2 + 3);
    const cellPadding = EdgeInsets.symmetric(horizontal: 3.5);
    const datePadding = EdgeInsetsDirectional.fromSTEB(8, 0, 2, 0);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
    );
    double measure(String text, TextStyle style, double padding) {
      painter.text = TextSpan(text: text, style: style);
      painter.layout();
      return painter.width.ceilToDouble() + padding;
    }

    final widths = [
      for (var i = 0; i < headings.length; i++)
        if (i == 0)
          columns[i].fold<double>(
            math.max(43.0, measure(headings[i], bold, datePadding.horizontal)),
            (width, value) =>
                math.max(width, measure(value, bold, datePadding.horizontal)),
          )
        else
          columns[i].fold<double>(
            math.max(44.0, measure(headings[i], bold, cellPadding.horizontal)),
            (width, value) =>
                math.max(width, measure(value, digits, cellPadding.horizontal)),
          ),
    ];
    painter.dispose();

    Widget cell(String value, String label, int column, int row) => Container(
      height: rowHeight,
      color: row == -1
          ? headerColor
          : row.isOdd
          ? stripe
          : colors.surface,
      alignment: column == 0
          ? AlignmentDirectional.centerStart
          : Alignment.center,
      padding: column == 0 ? datePadding : cellPadding,
      child: Text(
        value,
        semanticsLabel: label,
        style: row == -1 || column == 0 ? bold : digits,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    Widget column(int i, double width) => SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: cell(headings[i], names[i], i, -1)),
          for (var row = 0; row < days.length; row++)
            cell(
              columns[i][row],
              i == 0
                  ? fullDates[row]
                  : '${fullDates[row]}, ${names[i]}: ${days[row].values.containsKey(axes[i - 1]) ? columns[i][row] : l.summaryNoData}',
              i,
              row,
            ),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final available = constraints.maxWidth;
          final total = widths.fold(0.0, (sum, width) => sum + width);
          if (total <= available) {
            final extra = (available - total) / axes.length;
            return Row(
              children: [
                column(0, widths[0]),
                for (var i = 1; i < widths.length; i++)
                  column(i, widths[i] + extra),
              ],
            );
          }
          return Row(
            children: [
              column(0, math.min(widths[0], available / 2)),
              Expanded(
                child: SingleChildScrollView(
                  key: const ValueKey('summary-metrics-scroll'),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 1; i < widths.length; i++)
                        column(i, widths[i]),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
