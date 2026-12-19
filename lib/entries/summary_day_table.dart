part of 'summary_screen.dart';

class _DayTable extends StatefulWidget {
  const _DayTable({
    required this.data,
    required this.series,
    required this.width,
    required this.peakSleep,
    required this.selectedIndex,
    required this.onSelect,
  });
  final HistorySummary data;
  final List<_Series> series;
  final double width;
  final int peakSleep;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  State<_DayTable> createState() => _DayTableState();
}

class _DayTableState extends State<_DayTable> {
  final _horizontal = ScrollController(keepScrollOffset: false);
  Drag? _drag;

  @override
  void dispose() {
    _drag?.cancel();
    _horizontal.dispose();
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
    // Retain a touch target for horizontal scrolling next to the frozen date.
    final maxFrozen = math.max(available / 2, available - 48);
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
    final headerHeight = math.max(18.0, painter.preferredLineHeight + 3);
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
    final frozen = math.min(dateWidth, maxFrozen);
    final scroll = total + dateWidth > available;
    final space = scroll
        ? 0.0
        : (available - dateWidth - total) / series.length;
    final viewportWidth = available - frozen;
    final contentWidth = math.max(total, viewportWidth);

    Widget cell(
      String value,
      String label, {
      required bool header,
      bool date = false,
      Key? textKey,
    }) => Container(
      height: header ? headerHeight : rowHeight,
      alignment: date ? AlignmentDirectional.centerStart : Alignment.center,
      padding: date ? datePadding : cellPadding,
      child: Text(
        value,
        key: textKey,
        semanticsLabel: label,
        locale: locale,
        style: date
            ? dateStyle
            : header
            ? bold
            : digits,
        maxLines: date && !header && wrapDate ? 2 : 1,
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

    Widget row(int row) {
      final header = row < 0;
      final index = days.length - 1 - row;
      final day = header ? null : days[index];
      final semanticDate = day == null ? l.date : fullDates.format(day.date);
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
      final metrics = Row(
        children: [
          for (var i = 0; i < series.length; i++)
            SizedBox(
              width: widths[i] + space,
              child: metricCell(series[i], day, semanticDate),
            ),
        ],
      );
      final Widget contents;
      if (!scroll) {
        contents = metrics;
      } else if (header) {
        contents = SingleChildScrollView(
          key: const ValueKey('summary-metrics-scroll'),
          controller: _horizontal,
          scrollDirection: Axis.horizontal,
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
            }
          },
          onHorizontalDragUpdate: (details) => _drag?.update(details),
          onHorizontalDragEnd: (details) => _drag?.end(details),
          onHorizontalDragCancel: () => _drag?.cancel(),
          child: ClipRect(
            child: OverflowBox(
              minWidth: contentWidth,
              maxWidth: contentWidth,
              alignment: AlignmentDirectional.centerStart,
              child: AnimatedBuilder(
                animation: _horizontal,
                child: metrics,
                builder: (context, child) {
                  final offset = _horizontal.hasClients
                      ? _horizontal.offset
                      : 0.0;
                  return Transform.translate(
                    offset: Offset(
                      Directionality.of(context) == TextDirection.ltr
                          ? -offset
                          : offset,
                      0,
                    ),
                    child: child,
                  );
                },
              ),
            ),
          ),
        );
      }
      return ColoredBox(
        color: header
            ? headerColor
            : row.isOdd
            ? stripe
            : colors.surface,
        child: Semantics(
          header: header,
          child: Row(
            children: [
              SizedBox(
                width: scroll ? frozen : dateWidth,
                child: day == null
                    ? date
                    : Semantics(
                        button: true,
                        selected: index == widget.selectedIndex,
                        child: Material(
                          color: index == widget.selectedIndex
                              ? colors.primaryContainer
                              : Colors.transparent,
                          child: InkWell(
                            key: ValueKey(
                              'summary-day-${keyDates.format(day.date)}',
                            ),
                            onTap: () => widget.onSelect(index),
                            child: date,
                          ),
                        ),
                      ),
              ),
              Expanded(child: contents),
            ],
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
