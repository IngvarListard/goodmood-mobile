import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_presentation.dart';
import 'day_review_data.dart';

/// Per-scale day statistics with pinned names and a horizontally scrolling
/// metric area. The width of the metric area is measured from the displayed
/// strings so large text and localized numbers never clip.
class DayReviewComparison extends StatefulWidget {
  const DayReviewComparison({
    super.key,
    required this.scales,
    required this.projection,
  });

  /// Diary scale definitions in display order. Only scales present in
  /// [projection] are shown.
  final List<DiaryScale> scales;

  final DayReviewProjection projection;

  @override
  State<DayReviewComparison> createState() => _DayReviewComparisonState();
}

class _DayReviewComparisonState extends State<DayReviewComparison> {
  final ScrollController _horizontal = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    final number = NumberFormat('0.#', l.localeName);

    final rows = <_ComparisonRow>[];
    for (final scale in widget.scales) {
      final stats = widget.projection.statsFor(scale.id);
      if (stats == null) continue;
      rows.add(
        _ComparisonRow(
          scale: scale,
          name: diaryScaleName(l, scale),
          values: [
            _formatValue(number, stats.minimum),
            _formatValue(number, stats.mean),
            _formatValue(number, stats.maximum),
            _formatValue(number, stats.range),
            _formatDelta(number, l, stats),
          ],
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    final labels = [
      l.dayReviewMinimum,
      l.dayReviewMean,
      l.dayReviewMaximum,
      l.dayReviewRange,
      'Δ',
    ];

    final base = DefaultTextStyle.of(context).style
        .merge(theme.textTheme.bodySmall)
        .copyWith(
          fontSize: 13,
          height: 1.2,
          color: colors.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
          inherit: false,
        );
    final headerStyle = base.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: colors.onSurfaceVariant,
    );
    final nameStyle = base.copyWith(fontWeight: FontWeight.w600);
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
      height: 1.4,
    );
    final stripe = Color.lerp(colors.surface, colors.outlineVariant, .24)!;
    final headerColor = Color.lerp(colors.surface, colors.outlineVariant, .34)!;

    return Card.outlined(
      key: const ValueKey('day-review-comparison'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.dayReviewComparisonTitle,
              key: const ValueKey('day-review-comparison-title'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, constraints) => _buildTable(
                context: context,
                l: l,
                colors: colors,
                locale: locale,
                scaler: scaler,
                rows: rows,
                labels: labels,
                base: base,
                headerStyle: headerStyle,
                nameStyle: nameStyle,
                stripe: stripe,
                headerColor: headerColor,
                available: constraints.maxWidth,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l.dayReviewDeltaHint,
              key: const ValueKey('day-review-delta-hint'),
              style: hintStyle,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTable({
    required BuildContext context,
    required AppLocalizations l,
    required ColorScheme colors,
    required Locale locale,
    required TextScaler scaler,
    required List<_ComparisonRow> rows,
    required List<String> labels,
    required TextStyle base,
    required TextStyle headerStyle,
    required TextStyle nameStyle,
    required Color stripe,
    required Color headerColor,
    required double available,
  }) {
    const markerSize = 10.0;
    const nameGap = 6.0;
    const pinnedPadding = 8.0;
    const cellPadding = 4.0;
    const minRowHeight = 44.0;

    final direction = Directionality.of(context);
    final measurePainter = TextPainter(
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
    );
    double measure(String text, TextStyle style) {
      measurePainter.text = TextSpan(text: text, style: style);
      measurePainter.layout();
      return measurePainter.width.ceilToDouble();
    }

    double lineHeight(TextStyle style) {
      measurePainter.text = TextSpan(text: 'Ag', style: style);
      measurePainter.layout();
      return measurePainter.preferredLineHeight;
    }

    final wrapPainter = TextPainter(
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
      maxLines: 2,
      ellipsis: '…',
    );
    int wrappedLines(String text, TextStyle style, double maxWidth) {
      wrapPainter.text = TextSpan(text: text, style: style);
      wrapPainter.layout(maxWidth: math.max(1, maxWidth));
      return math.max(1, wrapPainter.computeLineMetrics().length);
    }

    var desiredPinned = measure(l.dayReviewScaleHeader, headerStyle);
    for (final row in rows) {
      desiredPinned = math.max(
        desiredPinned,
        markerSize + nameGap + measure(row.name, nameStyle),
      );
    }
    desiredPinned += pinnedPadding * 2;
    final ceiling = math.min(available, math.max(80.0, available * .46));
    final pinnedWidth = math.min(desiredPinned, ceiling);
    final nameWidth = math.max(
      1.0,
      pinnedWidth - pinnedPadding * 2 - markerSize - nameGap,
    );

    final nameLineHeight = lineHeight(nameStyle);
    final headerLineHeight = lineHeight(headerStyle);
    final rowHeights = [
      for (final row in rows)
        math.max(
          minRowHeight,
          wrappedLines(row.name, nameStyle, nameWidth) * nameLineHeight + 12,
        ),
    ];
    final headerHeight = math.max(
      36.0,
      wrappedLines(
                l.dayReviewScaleHeader,
                headerStyle,
                math.max(1, pinnedWidth - pinnedPadding * 2),
              ) *
              headerLineHeight +
          10,
    );

    final widths = <double>[];
    for (var column = 0; column < labels.length; column++) {
      var width = measure(labels[column], headerStyle);
      for (final row in rows) {
        width = math.max(width, measure(row.values[column], base));
      }
      widths.add(math.max(40.0, width + cellPadding * 2));
    }
    final naturalTotal = widths.fold<double>(0, (a, b) => a + b);
    final viewport = math.max(0.0, available - pinnedWidth);
    final slack = math.max(0.0, viewport - naturalTotal);
    final contentWidth = naturalTotal + slack;
    if (slack > 0) {
      final extra = slack / widths.length;
      for (var i = 0; i < widths.length; i++) {
        widths[i] += extra;
      }
    }
    measurePainter.dispose();
    wrapPainter.dispose();

    Widget metricText(String text, {Key? key, bool header = false}) => Text(
      text,
      key: key,
      style: header ? headerStyle : base,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      locale: locale,
    );

    Widget headerCell(int column) {
      final child = column == labels.length - 1
          ? Tooltip(
              message: l.dayReviewDeltaHint,
              child: metricText('Δ', header: true),
            )
          : metricText(labels[column], header: true);
      return SizedBox(
        width: widths[column],
        height: headerHeight,
        child: Semantics(
          header: true,
          child: Container(
            alignment: AlignmentDirectional.centerEnd,
            padding: const EdgeInsets.symmetric(horizontal: cellPadding),
            child: child,
          ),
        ),
      );
    }

    final pinnedHeader = SizedBox(
      width: pinnedWidth,
      height: headerHeight,
      child: Semantics(
        header: true,
        child: Container(
          decoration: BoxDecoration(
            color: headerColor,
            border: Border(right: BorderSide(color: colors.outlineVariant)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: pinnedPadding),
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            l.dayReviewScaleHeader,
            key: const ValueKey('day-review-scale-header'),
            style: headerStyle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            locale: locale,
          ),
        ),
      ),
    );

    final pinnedRows = <Widget>[];
    final metricRows = <Widget>[];
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      final row = rows[rowIndex];
      final height = rowHeights[rowIndex];
      final background = rowIndex.isOdd ? stripe : colors.surface;
      pinnedRows.add(
        SizedBox(
          width: pinnedWidth,
          height: height,
          child: Container(
            decoration: BoxDecoration(
              color: background,
              border: Border(right: BorderSide(color: colors.outlineVariant)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: pinnedPadding),
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              children: [
                DiaryScaleMarker(
                  marker: row.scale.marker,
                  color: row.scale.color,
                  size: markerSize,
                ),
                const SizedBox(width: nameGap),
                Expanded(
                  child: Text(
                    row.name,
                    key: ValueKey('day-review-comparison-name-${row.scale.id}'),
                    style: nameStyle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    locale: locale,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final cells = <Widget>[];
      for (var column = 0; column < labels.length; column++) {
        const names = ['minimum', 'mean', 'maximum', 'range', 'delta'];
        cells.add(
          SizedBox(
            width: widths[column],
            height: height,
            child: Container(
              alignment: AlignmentDirectional.centerEnd,
              padding: const EdgeInsets.symmetric(horizontal: cellPadding),
              child: metricText(
                row.values[column],
                key: ValueKey(
                  'day-review-comparison-${row.scale.id}-${names[column]}',
                ),
              ),
            ),
          ),
        );
      }
      metricRows.add(
        Container(
          width: contentWidth,
          height: height,
          color: background,
          child: Row(mainAxisSize: MainAxisSize.min, children: cells),
        ),
      );
    }

    final headerRow = Container(
      width: contentWidth,
      height: headerHeight,
      color: headerColor,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var column = 0; column < labels.length; column++)
            headerCell(column),
        ],
      ),
    );

    final horizontalArea = SingleChildScrollView(
      key: const ValueKey('day-review-comparison-scroll'),
      controller: _horizontal,
      scrollDirection: Axis.horizontal,
      physics: const ClampingScrollPhysics(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [headerRow, ...metricRows],
      ),
    );

    return Container(
      key: const ValueKey('day-review-comparison-table'),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [pinnedHeader, ...pinnedRows],
          ),
          Expanded(child: horizontalArea),
        ],
      ),
    );
  }
}

class _ComparisonRow {
  const _ComparisonRow({
    required this.scale,
    required this.name,
    required this.values,
  });

  final DiaryScale scale;
  final String name;

  /// minimum, mean, maximum, range, delta in that order.
  final List<String> values;
}

String _formatValue(NumberFormat number, num? value) =>
    value == null ? '—' : number.format(value);

String _formatDelta(
  NumberFormat number,
  AppLocalizations l,
  DayScaleStats stats,
) {
  switch (stats.deltaStatus) {
    case DayDeltaStatus.noRatings:
    case DayDeltaStatus.singleRating:
      return '—';
    case DayDeltaStatus.ambiguousTime:
      return l.dayReviewAmbiguousDelta;
    case DayDeltaStatus.exactOrder:
      final delta = stats.delta;
      if (delta == null) return '—';
      if (delta > 0) return '+${number.format(delta.abs())}';
      if (delta < 0) return '−${number.format(delta.abs())}';
      return number.format(0);
  }
}
