import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../scales/diary_scale.dart';
import 'entry.dart';

const double _plotHorizontalInset = 9;
const double _plotMinimumHeight = 132;
const double _markerSize = 10;
const double _haloRadius = 9;

/// 0–10 rating plot placed on factual local minutes within 00:00–24:00.
///
/// Missing values break the line of their own scale; zero is a real value.
/// Only minutes with at least one value for [scales] are selectable. Selection
/// details, entry rows and opening an entry belong to the surrounding page.
class DayReviewChart extends StatefulWidget {
  const DayReviewChart({
    super.key,
    required this.timedEntries,
    required this.scales,
    required this.valueFor,
    required this.selectedMinute,
    required this.onSelectMinute,
    required this.semanticLabel,
  });

  /// Entries with an exact event minute, ordered by minute then ID.
  final List<SavedEntry> timedEntries;

  /// Visible diary scales in display order.
  final List<DiaryScale> scales;

  /// Value for a scale and entry, or null when the entry has no such rating.
  final double? Function(SavedEntry entry, String scaleId) valueFor;

  /// Selected local minute (0–1439), or null when nothing is selected.
  final int? selectedMinute;

  /// Called with the nearest selectable minute, or an adjacent semantic move.
  final ValueChanged<int> onSelectMinute;

  /// Chart description supplied by the page localizer.
  final String semanticLabel;

  @override
  State<DayReviewChart> createState() => _DayReviewChartState();
}

class _PreviousMinuteIntent extends Intent {
  const _PreviousMinuteIntent();
}

class _NextMinuteIntent extends Intent {
  const _NextMinuteIntent();
}

class _PlotDatum {
  const _PlotDatum(this.minute, this.value);

  final int minute;
  final double value;
}

class _SeriesPlot {
  const _SeriesPlot(this.scale, this.segments);

  final DiaryScale scale;

  /// Contiguous runs of present values, in chronological entry order.
  final List<List<_PlotDatum>> segments;
}

typedef _PlotData = ({List<_SeriesPlot> series, List<int> minutes});

class _DayReviewChartState extends State<DayReviewChart> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'DayReviewChart');
  bool _showFocusHighlight = false;
  late _PlotData _plot;

  @override
  void initState() {
    super.initState();
    _plot = _buildPlotData(widget.timedEntries, widget.scales, widget.valueFor);
  }

  @override
  void didUpdateWidget(covariant DayReviewChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timedEntries != widget.timedEntries ||
        oldWidget.scales != widget.scales ||
        oldWidget.valueFor != widget.valueFor) {
      _plot = _buildPlotData(
        widget.timedEntries,
        widget.scales,
        widget.valueFor,
      );
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _moveSelection(List<int> minutes, {required bool forward}) {
    final target = forward
        ? _nextMinute(minutes, widget.selectedMinute)
        : _previousMinute(minutes, widget.selectedMinute);
    if (target != null) widget.onSelectMinute(target);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final axisStyle = DefaultTextStyle.of(context).style
        .merge(theme.textTheme.bodySmall)
        .copyWith(
          fontSize: 11,
          height: 1.2,
          color: colors.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
          inherit: false,
        );
    TextPainter measure(String text) => TextPainter(
      text: TextSpan(text: text, style: axisStyle),
      textDirection: direction,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();

    final yLabelSize = measure('10');
    final labelHeight = math.max(yLabelSize.height, measure('00:00').height);
    final yLabelWidth = yLabelSize.width;
    final plotHeight = math.max(_plotMinimumHeight, labelHeight * 5 + 8);
    final verticalInset = math.max(_plotHorizontalInset, labelHeight / 2);
    final gutter = yLabelWidth + 6;
    final minutes = _plot.minutes;
    final previous = _previousMinute(minutes, widget.selectedMinute);
    final next = _nextMinute(minutes, widget.selectedMinute);
    final selectedLabel = widget.selectedMinute == null
        ? null
        : _formatClock(context, widget.selectedMinute!);
    final previousLabel = previous == null
        ? null
        : _formatClock(context, previous);
    final nextLabel = next == null ? null : _formatClock(context, next);

    return Semantics(
      key: const ValueKey('day-review-chart-semantics'),
      container: true,
      label: widget.semanticLabel,
      value: selectedLabel,
      decreasedValue: selectedLabel == null ? null : previousLabel,
      increasedValue: selectedLabel == null ? null : nextLabel,
      onDecrease: previous == null
          ? null
          : () => widget.onSelectMinute(previous),
      onIncrease: next == null ? null : () => widget.onSelectMinute(next),
      child: FocusableActionDetector(
        focusNode: _focusNode,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowLeft):
              _PreviousMinuteIntent(),
          SingleActivator(LogicalKeyboardKey.arrowUp): _PreviousMinuteIntent(),
          SingleActivator(LogicalKeyboardKey.arrowRight): _NextMinuteIntent(),
          SingleActivator(LogicalKeyboardKey.arrowDown): _NextMinuteIntent(),
        },
        actions: <Type, Action<Intent>>{
          _PreviousMinuteIntent: CallbackAction<_PreviousMinuteIntent>(
            onInvoke: (_) {
              _moveSelection(minutes, forward: false);
              return null;
            },
          ),
          _NextMinuteIntent: CallbackAction<_NextMinuteIntent>(
            onInvoke: (_) {
              _moveSelection(minutes, forward: true);
              return null;
            },
          ),
        },
        onShowFocusHighlight: (show) {
          if (show != _showFocusHighlight) {
            setState(() => _showFocusHighlight = show);
          }
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final plotWidth = math.max(0.0, width - gutter);
            final plotAreaSize = Size(
              plotWidth,
              plotHeight + verticalInset * 2,
            );
            final plotRect = _plotRectFor(plotAreaSize, verticalInset);

            final yLabels = <Widget>[
              for (var value = 0; value <= 10; value += 2)
                Positioned(
                  right: 6,
                  top:
                      verticalInset +
                      plotHeight * (1 - value / 10) -
                      yLabelSize.height / 2,
                  width: yLabelWidth,
                  child: Text(
                    '$value',
                    maxLines: 1,
                    softWrap: false,
                    textAlign: TextAlign.right,
                    style: axisStyle,
                  ),
                ),
            ];

            final plotLeft = gutter + _plotHorizontalInset;
            final plotRight = gutter + plotWidth - _plotHorizontalInset;
            final plotSpan = math.max(0.0, plotRight - plotLeft);
            final occupied = <({double left, double right})>[];
            final xLabels = <Widget>[];
            void addTick(int hour, String label) {
              final textWidth = measure(label).width;
              final fraction = hour / 24;
              final anchor = plotLeft + plotSpan * fraction;
              final left =
                  (hour == 0
                          ? anchor
                          : hour == 24
                          ? anchor - textWidth
                          : anchor - textWidth / 2)
                      .clamp(0.0, math.max(0.0, width - textWidth))
                      .toDouble();
              final right = left + textWidth;
              const gap = 4.0;
              if (occupied.any(
                (item) => left < item.right + gap && right > item.left - gap,
              )) {
                return;
              }
              occupied.add((left: left, right: right));
              xLabels.add(
                Positioned(
                  left: left,
                  top: 0,
                  width: textWidth,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: axisStyle,
                  ),
                ),
              );
            }

            addTick(0, '00:00');
            addTick(24, '24:00');
            addTick(12, '12:00');
            addTick(6, '06:00');
            addTick(18, '18:00');

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: plotAreaSize.height,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: gutter,
                        child: ExcludeSemantics(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: yLabels,
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          key: const ValueKey('day-review-chart-target'),
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTapUp: (details) {
                            if (minutes.isEmpty || plotRect.width <= 0) {
                              return;
                            }
                            _focusNode.requestFocus();
                            final fraction =
                                ((details.localPosition.dx - plotRect.left) /
                                        plotRect.width)
                                    .clamp(0.0, 1.0);
                            final target = _nearestMinute(
                              minutes,
                              fraction * 1440,
                            );
                            if (target != null) {
                              widget.onSelectMinute(target);
                            }
                          },
                          child: CustomPaint(
                            key: const ValueKey('day-review-chart-plot'),
                            painter: _ChartPainter(
                              series: _plot.series,
                              minutes: minutes,
                              selectedMinute: widget.selectedMinute,
                              verticalInset: verticalInset,
                              grid: colors.outlineVariant,
                              muted: colors.onSurfaceVariant,
                              surface: colors.surface,
                              ink: colors.onSurface,
                              primary: colors.primary,
                              focusHighlight: _showFocusHighlight,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: labelHeight,
                  width: width,
                  child: ExcludeSemantics(
                    child: Stack(clipBehavior: Clip.none, children: xLabels),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

_PlotData _buildPlotData(
  List<SavedEntry> timedEntries,
  List<DiaryScale> scales,
  double? Function(SavedEntry entry, String scaleId) valueFor,
) {
  final minutes = <int>{};
  final series = <_SeriesPlot>[];
  for (final scale in scales) {
    final segments = <List<_PlotDatum>>[];
    var current = <_PlotDatum>[];
    for (final saved in timedEntries) {
      final minute = saved.entry.eventMinuteOfDay;
      final value = minute == null ? null : valueFor(saved, scale.id);
      if (minute == null || value == null) {
        if (current.isNotEmpty) {
          segments.add(current);
          current = <_PlotDatum>[];
        }
        continue;
      }
      current.add(_PlotDatum(minute, value.clamp(0.0, 10.0).toDouble()));
      minutes.add(minute);
    }
    if (current.isNotEmpty) segments.add(current);
    series.add(_SeriesPlot(scale, segments));
  }
  return (series: series, minutes: minutes.toList()..sort());
}

int? _previousMinute(List<int> minutes, int? selected) {
  if (minutes.isEmpty) return null;
  if (selected == null) return minutes.last;
  for (var i = minutes.length - 1; i >= 0; i--) {
    if (minutes[i] < selected) return minutes[i];
  }
  return null;
}

int? _nextMinute(List<int> minutes, int? selected) {
  if (minutes.isEmpty) return null;
  if (selected == null) return minutes.first;
  for (final minute in minutes) {
    if (minute > selected) return minute;
  }
  return null;
}

int? _nearestMinute(List<int> minutes, double target) {
  if (minutes.isEmpty) return null;
  var nearest = minutes.first;
  var distance = (nearest - target).abs();
  for (var i = 1; i < minutes.length; i++) {
    final minute = minutes[i];
    final candidate = (minute - target).abs();
    if (candidate < distance) {
      nearest = minute;
      distance = candidate;
    }
  }
  return nearest;
}

String _formatClock(BuildContext context, int minute) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

Rect _plotRectFor(Size size, double verticalInset) => Rect.fromLTRB(
  _plotHorizontalInset,
  verticalInset,
  math.max(_plotHorizontalInset, size.width - _plotHorizontalInset),
  verticalInset + math.max(0.0, size.height - verticalInset * 2),
);

double _xFor(Rect plot, double minute) =>
    plot.left + plot.width * (minute / 1440);

double _yFor(Rect plot, double value) =>
    plot.bottom - plot.height * (value / 10);

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.series,
    required this.minutes,
    required this.selectedMinute,
    required this.verticalInset,
    required this.grid,
    required this.muted,
    required this.surface,
    required this.ink,
    required this.primary,
    required this.focusHighlight,
  });

  final List<_SeriesPlot> series;
  final List<int> minutes;
  final int? selectedMinute;
  final double verticalInset;
  final Color grid;
  final Color muted;
  final Color surface;
  final Color ink;
  final Color primary;
  final bool focusHighlight;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = _plotRectFor(size, verticalInset);
    if (plot.width <= 0 || plot.height <= 0) return;

    for (var value = 0; value <= 10; value += 2) {
      final y = _yFor(plot, value.toDouble());
      final paint = Paint()
        ..color = value == 0 ? muted.withValues(alpha: .45) : grid
        ..strokeWidth = 1;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), paint);
    }

    final verticalPaint = Paint()
      ..color = grid.withValues(alpha: .65)
      ..strokeWidth = 1;
    for (final hour in const [6, 12, 18]) {
      final x = _xFor(plot, (hour * 60).toDouble());
      for (var y = plot.top; y < plot.bottom; y += 6) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, math.min(y + 2, plot.bottom)),
          verticalPaint,
        );
      }
    }

    if (selectedMinute case final selected?) {
      final index = minutes.indexOf(selected);
      if (index >= 0) {
        final x = _xFor(plot, selected.toDouble());
        final left = index == 0
            ? plot.left
            : (_xFor(plot, minutes[index - 1].toDouble()) + x) / 2;
        final right = index == minutes.length - 1
            ? plot.right
            : (x + _xFor(plot, minutes[index + 1].toDouble())) / 2;
        if (right > left) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(left, 0, right, size.height),
              const Radius.circular(4),
            ),
            Paint()..color = primary.withValues(alpha: .07),
          );
        }
      }
    }

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final item in series) {
      final path = Path();
      var hasLine = false;
      for (final segment in item.segments) {
        if (segment.length < 2) continue;
        final first = segment.first;
        path.moveTo(
          _xFor(plot, first.minute.toDouble()),
          _yFor(plot, first.value),
        );
        for (var i = 1; i < segment.length; i++) {
          final datum = segment[i];
          path.lineTo(
            _xFor(plot, datum.minute.toDouble()),
            _yFor(plot, datum.value),
          );
        }
        hasLine = true;
      }
      if (hasLine) {
        linePaint.color = Color(item.scale.color).withValues(alpha: .9);
        canvas.drawPath(path, linePaint);
      }
    }

    for (final item in series) {
      final color = Color(item.scale.color);
      for (final segment in item.segments) {
        for (final datum in segment) {
          final point = Offset(
            _xFor(plot, datum.minute.toDouble()),
            _yFor(plot, datum.value),
          );
          final selected = datum.minute == selectedMinute;
          if (selected) {
            canvas.drawCircle(
              point,
              _haloRadius,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.6
                ..color = color.withValues(alpha: .6),
            );
          }
          _drawMarker(
            canvas,
            point,
            item.scale.marker,
            fill: color,
            stroke: selected ? ink : surface,
            strokeWidth: selected ? 1.9 : 1.6,
          );
        }
      }
    }

    if (focusHighlight) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(plot.deflate(1), const Radius.circular(6)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = primary,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      oldDelegate.series != series ||
      oldDelegate.minutes != minutes ||
      oldDelegate.selectedMinute != selectedMinute ||
      oldDelegate.verticalInset != verticalInset ||
      oldDelegate.grid != grid ||
      oldDelegate.muted != muted ||
      oldDelegate.surface != surface ||
      oldDelegate.ink != ink ||
      oldDelegate.primary != primary ||
      oldDelegate.focusHighlight != focusHighlight;
}

void _drawMarker(
  Canvas canvas,
  Offset center,
  ScaleMarker marker, {
  required Color fill,
  required Color stroke,
  required double strokeWidth,
}) {
  final fillPaint = Paint()
    ..style = PaintingStyle.fill
    ..color = fill;
  final strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..color = stroke
    ..strokeWidth = strokeWidth
    ..strokeJoin = StrokeJoin.round;
  final half = _markerSize / 2;
  switch (marker) {
    case ScaleMarker.circle:
      final radius = half * .7;
      canvas.drawCircle(center, radius, fillPaint);
      canvas.drawCircle(center, radius, strokePaint);
    case ScaleMarker.square:
      final extent = half * .7;
      final shape = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: extent * 2, height: extent * 2),
        const Radius.circular(.5),
      );
      canvas.drawRRect(shape, fillPaint);
      canvas.drawRRect(shape, strokePaint);
    case ScaleMarker.triangle:
      final path = Path()
        ..moveTo(center.dx, center.dy - half * .8)
        ..lineTo(center.dx + half * .8, center.dy + half * .7)
        ..lineTo(center.dx - half * .8, center.dy + half * .7)
        ..close();
      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, strokePaint);
    case ScaleMarker.diamond:
      final path = Path()
        ..moveTo(center.dx, center.dy - half * .85)
        ..lineTo(center.dx + half * .85, center.dy)
        ..lineTo(center.dx, center.dy + half * .85)
        ..lineTo(center.dx - half * .85, center.dy)
        ..close();
      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, strokePaint);
  }
}
