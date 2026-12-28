part of 'summary_screen.dart';

class _DayTable extends StatefulWidget {
  const _DayTable({
    required this.data,
    required this.series,
    required this.width,
    required this.peakSleep,
    required this.selectedIndex,
    required this.onOpenDay,
  });
  final HistorySummary data;
  final List<_Series> series;
  final double width;
  final int peakSleep;
  final int selectedIndex;
  final ValueChanged<DateTime> onOpenDay;

  @override
  State<_DayTable> createState() => _DayTableState();
}

class _DayTableState extends State<_DayTable> {
  final _horizontal = ScrollController(keepScrollOffset: false);
  final _horizontalOffset = ValueNotifier<double>(0);
  Drag? _drag;
  double? _manualDragOffset;
  double _maxHorizontalExtent = 0;

  @override
  void initState() {
    super.initState();
    _horizontal.addListener(_trackHorizontalOffset);
  }

  void _trackHorizontalOffset() {
    if (!_horizontal.hasClients) return;
    _horizontalOffset.value = _horizontal.offset;
  }

  @override
  void dispose() {
    _drag?.cancel();
    _horizontal.removeListener(_trackHorizontalOffset);
    _horizontal.dispose();
    _horizontalOffset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context);
    final colors = Theme.of(context).colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    final days = widget.data.days;
    final series = widget.series;
    final first = days.first.date;
    final last = days.last.date;
    final singleYear = first.year == last.year;
    final compactDates = singleYear && first.month == last.month;
    final fullDates = DateFormat.yMMMd(l.localeName);
    final keyDates = DateFormat('yyyy-MM-dd', 'en');
    final displayedDates = singleYear
        ? DateFormat.MMMd(l.localeName)
        : DateFormat.yMd(l.localeName);
    final number = NumberFormat('0.##', l.localeName);
    final stripe = Color.lerp(colors.surface, colors.outlineVariant, .24)!;
    final headerColor = Color.lerp(colors.surface, colors.outlineVariant, .34)!;
    final digits = TextStyle(
      color: colors.onSurface,
      fontSize: 10.5,
      height: 1.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final bold = digits.copyWith(fontWeight: FontWeight.w700);
    // Measure dates with the same resolved style Text will paint, including
    // the theme's font, letter spacing, and the user's text scaling.
    final dateStyle = DefaultTextStyle.of(context).style
        .merge(bold)
        .copyWith(inherit: false);
    const cellPadding = EdgeInsets.symmetric(horizontal: 3.5);
    const datePadding = EdgeInsetsDirectional.fromSTEB(8, 0, 2, 0);
    final dateHeading = locale.languageCode == 'ru' ? 'День' : l.date;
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

    var dateWidth = math.max(
      48.0,
      measure(dateHeading, dateStyle, datePadding.horizontal),
    );
    if (!compactDates) {
      // Sample month labels, not the dates in the selected window.
      for (var month = 1; month <= 12; month++) {
        final sample = DateTime(8888, month, 28);
        dateWidth = math.max(
          dateWidth,
          measure(
            displayedDates.format(sample),
            dateStyle,
            datePadding.horizontal,
          ),
        );
      }
    } else {
      dateWidth = math.max(
        dateWidth,
        measure('28', dateStyle, datePadding.horizontal),
      );
    }
    final available = widget.width;
    final cap = digits.copyWith(fontWeight: FontWeight.w700);
    final maxCount = days.fold<int>(
      0,
      (value, day) => math.max(value, day.entryCount),
    );
    final badgeWidth = math.max(24.0, measure('$maxCount', cap, 14));
    final countHeader = measure(l.dayReviewEntries, bold, 0);
    final countContentWidth = badgeWidth + 4 + 16 + cellPadding.horizontal;
    final measuredCountWidth = math.max(
      56.0,
      math.max(countContentWidth, countHeader / 2 + cellPadding.horizontal),
    );
    // Keep room for the frozen date and a scrollable metrics target even at
    // extreme text scaling.
    final countWidth = math.min(
      measuredCountWidth,
      math.max(56.0, available - 96),
    );
    final countHeaderLines = countHeader + cellPadding.horizontal <= countWidth
        ? 1
        : 2;
    final maxFrozen = series.isEmpty
        ? math.max(0.0, available - countWidth)
        : math.max(48.0, available - countWidth - 32);
    final wrapDate = !singleYear && dateWidth > maxFrozen;
    final dayAndMonth = wrapDate ? DateFormat.Md(l.localeName) : null;
    final year = wrapDate ? DateFormat.y(l.localeName) : null;
    if (dayAndMonth != null) {
      final sample = DateTime(8888, 12, 28);
      dateWidth = math.max(
        measure(dateHeading, dateStyle, datePadding.horizontal),
        math.max(
          measure(
            dayAndMonth.format(sample),
            dateStyle,
            datePadding.horizontal,
          ),
          measure(year!.format(sample), dateStyle, datePadding.horizontal),
        ),
      );
    }
    painter.text = TextSpan(text: '0', style: dateStyle);
    final headerHeight = math.max(
      18.0,
      painter.preferredLineHeight * countHeaderLines + 3,
    );
    final rowHeight = math.max(
      48.0,
      painter.preferredLineHeight * (wrapDate ? 2 : 1) + 3,
    );
    final numericWidth = math.max(
      measure(number.format(8.88), digits, cellPadding.horizontal),
      measure('—', digits, cellPadding.horizontal),
    );
    final widths = [
      for (final item in series)
        math.max(
          44.0,
          math.max(
            item.id == sleepSeriesId
                ? measure(
                    l.summarySleepDuration(widget.peakSleep ~/ 60, '00'),
                    digits,
                    cellPadding.horizontal,
                  )
                : numericWidth,
            measure(item.name, bold, cellPadding.horizontal),
          ),
        ),
    ];
    painter.dispose();

    final total = widths.fold<double>(0, (a, b) => a + b);
    final naturalTotal = dateWidth + total + countWidth;
    final scroll = series.isNotEmpty && naturalTotal > available;
    final frozen = scroll || series.isEmpty
        ? math.min(dateWidth, maxFrozen)
        : dateWidth;
    final space = scroll || series.isEmpty
        ? 0.0
        : (available - dateWidth - countWidth - total) / series.length;
    final viewportWidth = math.max(0.0, available - frozen - countWidth);
    final contentWidth = math.max(total + space * series.length, viewportWidth);
    _maxHorizontalExtent = math.max(0.0, contentWidth - viewportWidth);

    Widget cell(
      String value,
      String label, {
      required bool header,
      bool date = false,
      Key? textKey,
      TextStyle? style,
      int? maxLines,
    }) => Container(
      height: header ? headerHeight : rowHeight,
      alignment: date ? AlignmentDirectional.centerStart : Alignment.center,
      padding: date ? datePadding : cellPadding,
      child: Text(
        value,
        key: textKey,
        semanticsLabel: label,
        locale: locale,
        style:
            style ??
            (date
                ? dateStyle
                : header
                ? bold
                : digits),
        maxLines: maxLines ?? (date && !header && wrapDate ? 2 : 1),
        overflow: TextOverflow.ellipsis,
      ),
    );

    Widget metricCell(_Series series, SummaryDay? day, String date) {
      if (day == null) {
        return cell(
          series.name,
          series.name,
          header: true,
          textKey: series.id == sleepSeriesId
              ? const ValueKey('summary-sleep-heading')
              : null,
        );
      }
      final value = _dayValue(l, number, series, day);
      return cell(
        value ?? '—',
        '$date, ${series.name}: ${value ?? l.summaryNoData}',
        header: false,
      );
    }

    Widget countBadge(SummaryDay day, String key) {
      final zero = day.entryCount == 0;
      return Container(
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: zero
              ? Color.alphaBlend(
                  colors.outlineVariant.withValues(alpha: .55),
                  colors.surface,
                )
              : colors.primaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '${day.entryCount}',
          key: ValueKey('summary-day-count-$key'),
          semanticsLabel: dayReviewEntryCount(context, day.entryCount),
          locale: locale,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: cap.copyWith(
            color: zero ? colors.onSurfaceVariant : colors.onPrimaryContainer,
          ),
        ),
      );
    }

    Widget countCell(SummaryDay? day, String key, String semanticDate) {
      if (day == null) {
        return cell(
          l.dayReviewEntries,
          l.dayReviewEntries,
          header: true,
          maxLines: countHeaderLines,
        );
      }
      final openable = day.entryCount > 0;
      return Container(
        height: rowHeight,
        padding: cellPadding,
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: countBadge(day, key)),
            if (openable) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                key: ValueKey('summary-day-arrow-$key'),
                size: 16,
                color: colors.primary,
              ),
            ],
          ],
        ),
      );
    }

    Widget row(int row) {
      final header = row < 0;
      final index = days.length - 1 - row;
      final day = header ? null : days[index];
      final semanticDate = day == null ? l.date : fullDates.format(day.date);
      final key = day == null ? '' : keyDates.format(day.date);
      final date = cell(
        day == null
            ? dateHeading
            : compactDates
            ? '${day.date.day}'
            : wrapDate
            ? '${dayAndMonth!.format(day.date)}\n${year!.format(day.date)}'
            : displayedDates.format(day.date),
        semanticDate,
        header: header,
        date: true,
      );
      final metrics = series.isEmpty
          ? const SizedBox.shrink()
          : Row(
              children: [
                for (var i = 0; i < series.length; i++)
                  SizedBox(
                    width: widths[i] + space,
                    child: metricCell(series[i], day, semanticDate),
                  ),
              ],
            );
      final Widget contents;
      if (series.isEmpty || !scroll) {
        contents = metrics;
      } else if (header) {
        contents = _MetricsHeader(
          controller: _horizontal,
          offset: _horizontalOffset,
          child: metrics,
        );
      } else {
        // All visible rows follow the header's one ScrollPosition. A drag on
        // a metric cell drives the same gesture (including its fling).
        contents = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (details) {
            if (_horizontal.hasClients) {
              _drag = _horizontal.position.drag(details, () => _drag = null);
            } else {
              _manualDragOffset = _horizontalOffset.value;
            }
          },
          onHorizontalDragUpdate: (details) {
            if (_drag case final drag?) {
              drag.update(details);
            } else if (_manualDragOffset case final start?) {
              final delta = details.primaryDelta ?? 0;
              final next =
                  (start +
                          (Directionality.of(context) == TextDirection.ltr
                              ? -delta
                              : delta))
                      .clamp(0.0, _maxHorizontalExtent)
                      .toDouble();
              _manualDragOffset = next;
              _horizontalOffset.value = next;
            }
          },
          onHorizontalDragEnd: (details) {
            _drag?.end(details);
            _drag = null;
            _manualDragOffset = null;
          },
          onHorizontalDragCancel: () {
            _drag?.cancel();
            _drag = null;
            _manualDragOffset = null;
          },
          child: ClipRect(
            child: OverflowBox(
              minWidth: contentWidth,
              maxWidth: contentWidth,
              alignment: AlignmentDirectional.centerStart,
              child: AnimatedBuilder(
                animation: _horizontalOffset,
                child: metrics,
                builder: (context, child) => Transform.translate(
                  offset: Offset(
                    Directionality.of(context) == TextDirection.ltr
                        ? -_horizontalOffset.value
                        : _horizontalOffset.value,
                    0,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        );
      }
      final dateCell = SizedBox(
        width: frozen,
        child: header
            ? date
            : ColoredBox(
                color: index == widget.selectedIndex
                    ? colors.primaryContainer
                    : Colors.transparent,
                child: date,
              ),
      );
      final count = SizedBox(
        width: countWidth,
        child: countCell(day, key, semanticDate),
      );
      final line = Row(
        children: [
          dateCell,
          Expanded(child: contents),
          count,
        ],
      );
      if (header) {
        return ColoredBox(
          color: headerColor,
          child: Semantics(header: true, child: line),
        );
      }
      final openable = day!.entryCount > 0;
      final label = [
        semanticDate,
        for (final item in series)
          '${item.name}: ${_dayValue(l, number, item, day) ?? l.summaryNoData}',
        dayReviewEntryCount(context, day.entryCount),
      ].join(', ');
      return Semantics(
        button: openable,
        enabled: openable,
        label: label,
        onTap: openable ? () => widget.onOpenDay(day.date) : null,
        excludeSemantics: true,
        child: Material(
          color: row.isOdd ? stripe : colors.surface,
          child: InkWell(
            key: ValueKey('summary-day-$key'),
            excludeFromSemantics: true,
            onTap: openable ? () => widget.onOpenDay(day.date) : null,
            child: line,
          ),
        ),
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: row(-1)),
        SliverFixedExtentList.builder(
          itemExtent: rowHeight,
          itemCount: days.length,
          itemBuilder: (_, index) => row(index),
        ),
      ],
    );
  }
}

class _MetricsHeader extends StatefulWidget {
  const _MetricsHeader({
    required this.controller,
    required this.offset,
    required this.child,
  });

  final ScrollController controller;
  final ValueListenable<double> offset;
  final Widget child;

  @override
  State<_MetricsHeader> createState() => _MetricsHeaderState();
}

class _MetricsHeaderState extends State<_MetricsHeader> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
  }

  void _restore() {
    if (!mounted || !widget.controller.hasClients) return;
    final position = widget.controller.position;
    final target = widget.offset.value
        .clamp(0.0, position.maxScrollExtent)
        .toDouble();
    if ((position.pixels - target).abs() > .5) {
      widget.controller.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey('summary-metrics-scroll'),
    controller: widget.controller,
    scrollDirection: Axis.horizontal,
    child: widget.child,
  );
}
