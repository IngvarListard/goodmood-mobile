part of 'summary_screen.dart';

const _quickDays = [3, 7, 30];

DateTime _shiftDay(DateTime day, int offset) =>
    DateTime(day.year, day.month, day.day + offset);

String _rangeLabel(
  SummaryWindow range,
  AppLocalizations l, {
  bool compact = true,
}) {
  final locale = l.localeName;
  final from = range.start;
  final through = range.through;
  final full = DateFormat.yMMMd(locale);
  final end = full.format(through);
  if (range.days == 1) return end;
  if (!compact || from.year != through.year) {
    return '${full.format(from)} – $end';
  }
  if (from.month != through.month) {
    return '${DateFormat.MMMd(locale).format(from)} – $end';
  }
  final day = DateFormat.d(locale);
  final lastDay = day.format(through);
  // Format the complete date first so Russian uses the genitive month.
  // In both supported locales the day precedes the year.
  return DateFormat.yMMMMd(locale)
      .format(through)
      .replaceFirst(RegExp('\\b$lastDay\\b'), '${day.format(from)}–$lastDay');
}

class _DateBar extends StatelessWidget {
  const _DateBar({
    required this.range,
    required this.onDate,
    required this.onPrevious,
    required this.onNext,
  });

  final SummaryWindow range;
  final VoidCallback onDate;
  final VoidCallback? onPrevious, onNext;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        IconButton(
          key: const ValueKey('summary-prev'),
          tooltip: l.summaryPrevious,
          icon: const Icon(Icons.chevron_left),
          onPressed: onPrevious,
        ),
        Expanded(
          child: FilledButton.tonal(
            key: const ValueKey('summary-date'),
            onPressed: onDate,
            style: FilledButton.styleFrom(
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.onPrimaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: const Size(48, 40),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.calendar_today_outlined, size: 15),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _rangeLabel(range, l),
                    semanticsLabel: _rangeLabel(range, l, compact: false),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('summary-next'),
          tooltip: l.summaryNext,
          icon: const Icon(Icons.chevron_right),
          onPressed: onNext,
        ),
      ],
    );
  }
}

class _PeriodBar extends StatelessWidget {
  const _PeriodBar({
    required this.window,
    required this.onChanged,
    required this.onMore,
  });

  final SummaryWindow window;
  final ValueChanged<int> onChanged;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final green = theme.brightness == Brightness.light
        ? const Color(0xff285631)
        : colors.primary;
    const radius = BorderRadius.all(Radius.circular(7));
    final moreSelected = !_quickDays.contains(window.days);
    const textStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      height: 1.2,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final baseHeight = math.max(25.0, scaler.scale(12) * 1.2 + 6);
    final labels = [
      for (final days in _quickDays) l.summaryWindow(days),
      moreSelected ? l.summaryWindow(window.days) : l.summaryMore,
    ];
    Widget button(
      String label, {
      required bool selected,
      VoidCallback? activate,
      bool more = false,
      required double height,
    }) => Semantics(
      selected: selected,
      child: TextButton(
        key: more ? const ValueKey('summary-more') : null,
        onPressed: activate,
        style: TextButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          minimumSize: Size(0, height),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          backgroundColor: selected ? green : Colors.transparent,
          foregroundColor: selected
              ? colors.onPrimary
              : colors.onSurfaceVariant,
          shape: const RoundedRectangleBorder(borderRadius: radius),
          textStyle: textStyle,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (selected && !more) const Icon(Icons.check, size: 13),
            Flexible(child: Text(label, textAlign: TextAlign.center)),
            if (more) const Icon(Icons.expand_more, size: 15),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: scaler,
          locale: Localizations.localeOf(context),
        );
        final labelStyle =
            (theme.textButtonTheme.style?.textStyle?.resolve({}) ??
                    theme.textTheme.labelLarge)
                ?.merge(textStyle) ??
            textStyle;
        double labelSpace(int segment, double width) => math.max(
          0.0,
          width -
              4 -
              (segment == 3
                  ? 15
                  : _quickDays[segment] == window.days
                  ? 13
                  : 0),
        );
        double measure(int segment, double width) {
          painter.text = TextSpan(text: labels[segment], style: labelStyle);
          painter.layout(maxWidth: labelSpace(segment, width));
          return painter.height;
        }

        final quarter = constraints.maxWidth / 4;
        var wrap = constraints.maxWidth < 430 && scaler.scale(12) > 18;
        if (!wrap) {
          painter.maxLines = 1;
          for (var i = 0; i < labels.length; i++) {
            measure(i, quarter);
            if (painter.didExceedMaxLines) {
              wrap = true;
              break;
            }
          }
          painter.maxLines = null;
        }
        final perRow = wrap ? 2 : 4;
        final width = constraints.maxWidth / perRow;
        var height = baseHeight;
        if (wrap) {
          for (var i = 0; i < labels.length; i++) {
            height = math.max(height, measure(i, width) + 6);
          }
        }
        painter.dispose();

        Widget row(int start) => Stack(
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
                for (var i = start; i < start + perRow; i++)
                  Expanded(
                    child: button(
                      labels[i],
                      height: height,
                      selected: i == 3
                          ? moreSelected
                          : window.days == _quickDays[i],
                      activate: i == 3
                          ? onMore
                          : SummaryWindow.supports(
                              _quickDays[i],
                              window.through,
                            )
                          ? () => onChanged(_quickDays[i])
                          : null,
                      more: i == 3,
                    ),
                  ),
              ],
            ),
          ],
        );

        return wrap
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [row(0), row(2), const SizedBox(height: 6)],
              )
            : row(0);
      },
    );
  }
}

class _WindowPreview extends StatelessWidget {
  const _WindowPreview(this.range);
  final SummaryWindow range;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Semantics(
      liveRegion: true,
      child: Text(
        key: const ValueKey('summary-range-preview'),
        l.summaryRangePreview(_rangeLabel(range, l)),
      ),
    );
  }
}

class _DurationDialog extends StatefulWidget {
  const _DurationDialog({required this.range});
  final SummaryWindow range;

  @override
  State<_DurationDialog> createState() => _DurationDialogState();
}

class _DurationDialogState extends State<_DurationDialog> {
  late final _input = TextEditingController(text: '${widget.range.days}');
  bool _submitted = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  static final _wholeNumber = RegExp(r'^\d+$');

  ({int? days, bool outOfRange}) _readDays() {
    final text = _input.text.trim();
    final whole = _wholeNumber.hasMatch(text);
    final days = whole ? int.tryParse(text) : null;
    final outOfRange =
        whole &&
        (days == null ||
            (days > 0 && !SummaryWindow.supports(days, widget.range.through)));
    return (
      days: !outOfRange && days != null && days > 0 ? days : null,
      outOfRange: outOfRange,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final (:days, :outOfRange) = _readDays();
    void apply() {
      if (_readDays().days case final days?) {
        Navigator.pop(context, days);
      } else {
        setState(() => _submitted = true);
      }
    }

    return AlertDialog(
      title: Text(l.summaryDuration),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.summaryDurationHint),
          Wrap(
            spacing: 8,
            children: [
              for (final preset in [90, 365])
                ChoiceChip(
                  key: ValueKey('summary-preset-$preset'),
                  label: Text(l.summaryWindow(preset)),
                  selected: days == preset,
                  onSelected:
                      SummaryWindow.supports(preset, widget.range.through)
                      ? (_) => setState(() => _input.text = '$preset')
                      : null,
                ),
            ],
          ),
          TextField(
            key: const ValueKey('summary-custom-days'),
            controller: _input,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => apply(),
            decoration: InputDecoration(
              labelText: l.summaryCustomDays,
              helperText: l.summaryCustomHint,
              helperMaxLines: 3,
              errorText: _submitted && days == null
                  ? (outOfRange
                        ? l.summaryDurationOutOfRange
                        : l.summaryCustomHint)
                  : null,
              errorMaxLines: 3,
            ),
          ),
          if (days != null) ...[
            const SizedBox(height: 12),
            _WindowPreview(
              SummaryWindow(days: days, through: widget.range.through),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('summary-apply'),
          onPressed: apply,
          child: Text(l.summaryApply),
        ),
      ],
    );
  }
}

class _EndDateDialog extends StatefulWidget {
  const _EndDateDialog({
    required this.range,
    required this.firstDate,
    required this.today,
  });
  final SummaryWindow range;
  final DateTime firstDate, today;

  @override
  State<_EndDateDialog> createState() => _EndDateDialogState();
}

class _EndDateDialogState extends State<_EndDateDialog> {
  late DateTime _selected = widget.range.through;
  final _input = TextEditingController();
  bool _editing = false;
  bool _submitted = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  bool _allowed(DateTime date) =>
      !date.isBefore(widget.firstDate) && !date.isAfter(widget.today);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    DateTime? readDate() =>
        _editing ? material.parseCompactDate(_input.text.trim()) : _selected;
    final parsed = readDate();
    final end = parsed != null && _allowed(parsed) ? parsed : null;
    void apply() {
      final end = readDate();
      if (end != null && _allowed(end)) {
        Navigator.pop(context, end);
      } else {
        setState(() => _submitted = true);
      }
    }

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      contentPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      scrollable: true,
      title: Text(l.summaryEndDate),
      content: SizedBox(
        width: 328,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                key: const ValueKey('summary-date-input-mode'),
                tooltip: _editing
                    ? material.calendarModeButtonLabel
                    : material.inputDateModeButtonLabel,
                icon: Icon(
                  _editing
                      ? Icons.calendar_today_outlined
                      : Icons.edit_outlined,
                ),
                onPressed: () => setState(() {
                  if (_editing) {
                    final end = readDate();
                    if (end != null && _allowed(end)) _selected = end;
                  } else {
                    _input.text = material.formatCompactDate(_selected);
                  }
                  _editing = !_editing;
                  _submitted = false;
                }),
              ),
            ),
            if (_editing)
              TextField(
                key: const ValueKey('summary-end-date-input'),
                controller: _input,
                keyboardType: TextInputType.datetime,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => apply(),
                decoration: InputDecoration(
                  labelText: material.dateInputLabel,
                  hintText: material.dateHelpText,
                  errorText: _submitted && end == null
                      ? (parsed == null
                            ? material.invalidDateFormatLabel
                            : material.dateOutOfRangeLabel)
                      : null,
                  errorMaxLines: 3,
                ),
              )
            else
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: CalendarDatePicker(
                  initialDate: _selected,
                  currentDate: widget.today,
                  firstDate: widget.firstDate,
                  lastDate: widget.today,
                  onDateChanged: (date) => setState(() => _selected = date),
                ),
              ),
            if (end != null) ...[
              const SizedBox(height: 12),
              _WindowPreview(
                SummaryWindow(days: widget.range.days, through: end),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('summary-apply'),
          onPressed: apply,
          child: Text(l.summaryApply),
        ),
      ],
    );
  }
}
