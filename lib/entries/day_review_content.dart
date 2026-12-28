import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_presentation.dart';
import 'day_review_chart.dart';
import 'day_review_comparison.dart';
import 'day_review_data.dart';
import 'entry.dart';
import 'history_summary.dart';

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

String _clock(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:'
    '${(minute % 60).toString().padLeft(2, '0')}';

String _periodLabel(AppLocalizations l, String? period) => switch (period) {
  'morning' => l.dayReviewPeriodMorning,
  'day' => l.dayReviewPeriodDay,
  'evening' => l.dayReviewPeriodEvening,
  _ => l.dayReviewUnknownTime,
};

double? _entryValue(
  DayReviewEntry entry,
  String scaleId,
  List<DiaryScale> allScales,
) {
  if (scaleId == summaryScaleId) {
    return HistorySummary.scoreEntry(entry.entry.ratings, allScales);
  }
  return entry.rating(scaleId)?.toDouble();
}

double? _savedValue(
  SavedEntry saved,
  String scaleId,
  List<DiaryScale> allScales,
) {
  if (scaleId == summaryScaleId) {
    return HistorySummary.scoreEntry(saved.entry.ratings, allScales);
  }
  return saved.entry.ratings[scaleId]?.toDouble();
}

String _entryLabel(
  AppLocalizations l,
  NumberFormat number,
  DayReviewEntry entry,
  List<DiaryScale> selectedScales,
  List<DiaryScale> allScales, {
  required String timeLabel,
}) {
  final parts = <String>[timeLabel];
  for (final scale in selectedScales) {
    final value = _entryValue(entry, scale.id, allScales);
    if (value != null) {
      parts.add('${diaryScaleName(l, scale)}: ${number.format(value)}');
    }
  }
  final note = entry.entry.note?.trim();
  if (note != null && note.isNotEmpty) parts.add(note);
  if (parts.length == 1) parts.add(l.dayReviewNoSelectedScores);
  return parts.join(', ');
}

/// Selectable active diary scales for a day review.
class DayReviewScaleSelector extends StatelessWidget {
  const DayReviewScaleSelector({
    super.key,
    required this.scales,
    required this.selectedIds,
    required this.onToggle,
  });

  /// Active catalog definitions in display order.
  final List<DiaryScale> scales;

  /// Selected IDs among [scales].
  final Set<String> selectedIds;

  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    if (scales.isEmpty) {
      return Text(
        l.dayReviewNoActiveScales,
        key: const ValueKey('day-review-no-active-scales'),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: colors.onSurfaceVariant),
      );
    }
    return Semantics(
      key: const ValueKey('day-review-scale-selector'),
      container: true,
      explicitChildNodes: true,
      label: l.dayReviewScales,
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final scale in scales)
            _ScaleChoice(
              key: ValueKey('day-review-scale-${scale.id}'),
              scale: scale,
              selected: selectedIds.contains(scale.id),
              onTap: () => onToggle(scale.id),
            ),
        ],
      ),
    );
  }
}

class _ScaleChoice extends StatelessWidget {
  const _ScaleChoice({
    super.key,
    required this.scale,
    required this.selected,
    required this.onTap,
  });

  final DiaryScale scale;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final ink = _seriesInk(Color(scale.color), colors);
    return Semantics(
      button: true,
      selected: selected,
      label: diaryScaleName(l, scale),
      onTap: onTap,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: FilterChip(
          selected: selected,
          onSelected: (_) => onTap(),
          showCheckmark: false,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          avatar: DiaryScaleMarker(
            marker: scale.marker,
            color: ink.toARGB32(),
            size: 12,
          ),
          label: Text(diaryScaleName(l, scale)),
          labelStyle: TextStyle(
            color: colors.onSurface,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          backgroundColor: Color.lerp(colors.surface, ink, .06),
          selectedColor: ink.withValues(alpha: .16),
          side: BorderSide(
            color: selected ? ink : colors.outlineVariant,
            width: 1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        ),
      ),
    );
  }
}

/// Loaded day view: chart, selection summary, comparison, and chronology.
class DayReviewContent extends StatefulWidget {
  const DayReviewContent({
    super.key,
    required this.projection,
    required this.allScales,
    required this.selectedScales,
    this.onOpenEntry,
  });

  final DayReviewProjection projection;

  /// All catalog definitions, including disabled scales, for the State
  /// formula. Never used to invent ratings.
  final List<DiaryScale> allScales;

  /// Selected active scales in display order.
  final List<DiaryScale> selectedScales;

  /// Opens the full entry detail for an entry ID.
  final Future<void> Function(int id)? onOpenEntry;

  @override
  State<DayReviewContent> createState() => _DayReviewContentState();
}

class _DayReviewContentState extends State<DayReviewContent> {
  int? _selectedMinute;

  void _selectMinute(int minute) {
    setState(() {
      _selectedMinute = _selectedMinute == minute ? null : minute;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final projection = widget.projection;
    final selectedScales = widget.selectedScales;
    final selectedMinute = _selectedMinute;
    final selectedEntries = selectedMinute == null
        ? const <DayReviewEntry>[]
        : [
            for (final entry in projection.timedEntries)
              if (entry.eventMinuteOfDay == selectedMinute) entry,
          ];
    final hasChartData =
        selectedScales.isNotEmpty &&
        projection.timedEntries.any(
          (entry) => selectedScales.any(
            (scale) => _entryValue(entry, scale.id, widget.allScales) != null,
          ),
        );
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(projection.date);
    final semanticScales = selectedScales
        .map((scale) => diaryScaleName(l, scale))
        .join(', ');

    return Column(
      key: const ValueKey('day-review-content'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card.outlined(
          key: const ValueKey('day-review-overview'),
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
                  MaterialLocalizations.of(context)
                      .formatFullDate(projection.date),
                  key: const ValueKey('day-review-loaded-date'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  l.dayReviewEntryCount(projection.entryCount),
                  key: const ValueKey('day-review-count'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card.outlined(
          key: const ValueKey('day-review-chart-section'),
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        l.dayReviewChartTitle,
                        key: const ValueKey('day-review-chart-title'),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '0–10',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (selectedScales.isEmpty)
                  Padding(
                    key: const ValueKey('day-review-chart-no-scales'),
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        l.dayReviewChartNoScales,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else if (!hasChartData)
                  Padding(
                    key: const ValueKey('day-review-chart-no-ratings'),
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        l.dayReviewChartNoTimed,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else ...[
                  DayReviewChart(
                    key: const ValueKey('day-review-chart'),
                    timedEntries: [
                      for (final entry in projection.timedEntries) entry.saved,
                    ],
                    scales: selectedScales,
                    valueFor: (saved, scaleId) =>
                        _savedValue(saved, scaleId, widget.allScales),
                    selectedMinute: selectedMinute,
                    onSelectMinute: _selectMinute,
                    semanticLabel: l.dayReviewChartSemantics(
                      semanticScales,
                      date,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (selectedEntries.isEmpty)
                    Text(
                      l.dayReviewChartHint,
                      key: const ValueKey('day-review-chart-hint'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    )
                  else
                    _SelectionSummary(
                      minute: selectedMinute!,
                      entries: selectedEntries,
                      selectedScales: selectedScales,
                      allScales: widget.allScales,
                      onOpenEntry: widget.onOpenEntry,
                    ),
                ],
              ],
            ),
          ),
        ),
        if (selectedScales.isNotEmpty) ...[
          const SizedBox(height: 12),
          DayReviewComparison(
            key: const ValueKey('day-review-comparison-section'),
            scales: selectedScales,
            projection: projection,
          ),
        ],
        const SizedBox(height: 16),
        Text(
          l.dayReviewTimelineTitle,
          key: const ValueKey('day-review-timeline-title'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (projection.timedEntries.isNotEmpty)
          _TimelineEntryList(
            entries: projection.timedEntries,
            allScales: widget.allScales,
            selectedScales: selectedScales,
            highlightedMinute: selectedMinute,
            onOpenEntry: widget.onOpenEntry,
          ),
        if (projection.untimedEntries.any(
          (entry) => entry.hasApproximatePeriod,
        )) ...[
          if (projection.timedEntries.isNotEmpty) const SizedBox(height: 12),
          Text(
            l.dayReviewApproximateTime,
            key: const ValueKey('day-review-approximate-header'),
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          _TimelineEntryList(
            entries: [
              for (final entry in projection.untimedEntries)
                if (entry.hasApproximatePeriod) entry,
            ],
            allScales: widget.allScales,
            selectedScales: selectedScales,
            approximate: true,
            onOpenEntry: widget.onOpenEntry,
          ),
        ],
        if (projection.untimedEntries.any((entry) => entry.hasUnknownTime)) ...[
          if (projection.timedEntries.isNotEmpty ||
              projection.untimedEntries.any(
                (entry) => entry.hasApproximatePeriod,
              ))
            const SizedBox(height: 12),
          Text(
            l.dayReviewUnknownTime,
            key: const ValueKey('day-review-unknown-header'),
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          _TimelineEntryList(
            entries: [
              for (final entry in projection.untimedEntries)
                if (entry.hasUnknownTime) entry,
            ],
            allScales: widget.allScales,
            selectedScales: selectedScales,
            onOpenEntry: widget.onOpenEntry,
          ),
        ],
      ],
    );
  }
}

class _SelectionSummary extends StatelessWidget {
  const _SelectionSummary({
    required this.minute,
    required this.entries,
    required this.selectedScales,
    required this.allScales,
    required this.onOpenEntry,
  });

  final int minute;
  final List<DayReviewEntry> entries;
  final List<DiaryScale> selectedScales;
  final List<DiaryScale> allScales;
  final Future<void> Function(int id)? onOpenEntry;

  Future<void> _open(BuildContext context) async {
    final open = onOpenEntry;
    if (open == null) return;
    if (entries.length == 1) {
      await open(entries.single.id);
      return;
    }
    final selectedId = await showDialog<int>(
      context: context,
      builder: (_) => _EntryChooserDialog(
        minute: minute,
        entries: entries,
        selectedScales: selectedScales,
        allScales: allScales,
      ),
    );
    if (selectedId != null && context.mounted) await open(selectedId);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final number = NumberFormat('0.##', l.localeName);
    return Semantics(
      key: const ValueKey('day-review-selection'),
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _clock(minute),
            key: const ValueKey('day-review-selection-time'),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          for (final entry in entries)
            Padding(
              key: ValueKey('day-review-selection-entry-${entry.id}'),
              padding: const EdgeInsets.only(bottom: 4),
              child: _ScoreWrap(
                entry: entry,
                scales: selectedScales,
                allScales: allScales,
                number: number,
                emptyLabel: l.dayReviewNoSelectedScores,
                showNames: true,
              ),
            ),
          const SizedBox(height: 4),
          FilledButton.tonal(
            key: const ValueKey('day-review-open-selected'),
            onPressed: onOpenEntry == null ? null : () => _open(context),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            child: Text(l.dayReviewOpenEntry),
          ),
        ],
      ),
    );
  }
}

class _EntryChooserDialog extends StatelessWidget {
  const _EntryChooserDialog({
    required this.minute,
    required this.entries,
    required this.selectedScales,
    required this.allScales,
  });

  final int minute;
  final List<DayReviewEntry> entries;
  final List<DiaryScale> selectedScales;
  final List<DiaryScale> allScales;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      key: const ValueKey('day-review-entry-chooser'),
      scrollable: true,
      title: Text(l.dayReviewChooseEntry),
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < entries.length; index++) ...[
              if (index > 0) const Divider(height: 1),
              _ChooserEntryRow(
                minute: minute,
                entry: entries[index],
                selectedScales: selectedScales,
                allScales: allScales,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('day-review-choose-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
      ],
    );
  }
}

class _ChooserEntryRow extends StatelessWidget {
  const _ChooserEntryRow({
    required this.minute,
    required this.entry,
    required this.selectedScales,
    required this.allScales,
  });

  final int minute;
  final DayReviewEntry entry;
  final List<DiaryScale> selectedScales;
  final List<DiaryScale> allScales;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final number = NumberFormat('0.##', l.localeName);
    final timeLabel = _clock(minute);
    final note = entry.entry.note?.trim();
    final hasNote = note != null && note.isNotEmpty;
    final label = _entryLabel(
      l,
      number,
      entry,
      selectedScales,
      allScales,
      timeLabel: timeLabel,
    );
    void select() => Navigator.of(context).pop(entry.id);
    return Semantics(
      key: ValueKey('day-review-choose-entry-${entry.id}'),
      button: true,
      label: label,
      onTap: select,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: select,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 48,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    timeLabel,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  _ScoreWrap(
                    entry: entry,
                    scales: selectedScales,
                    allScales: allScales,
                    number: number,
                    emptyLabel: l.dayReviewNoSelectedScores,
                    showNames: true,
                  ),
                  if (hasNote) ...[
                    const SizedBox(height: 4),
                    Text(
                      note,
                      key: ValueKey('day-review-choose-note-${entry.id}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineEntryList extends StatelessWidget {
  const _TimelineEntryList({
    required this.entries,
    required this.allScales,
    required this.selectedScales,
    this.highlightedMinute,
    this.approximate = false,
    this.onOpenEntry,
  });

  final List<DayReviewEntry> entries;
  final List<DiaryScale> allScales;
  final List<DiaryScale> selectedScales;
  final int? highlightedMinute;
  final bool approximate;
  final Future<void> Function(int id)? onOpenEntry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < entries.length; index++)
          Padding(
            padding: EdgeInsets.only(
              bottom: index + 1 == entries.length ? 0 : 8,
            ),
            child: _TimelineEntryTile(
              entry: entries[index],
              allScales: allScales,
              selectedScales: selectedScales,
              highlighted:
                  highlightedMinute != null &&
                  entries[index].eventMinuteOfDay == highlightedMinute,
              approximate: approximate,
              onOpenEntry: onOpenEntry,
            ),
          ),
      ],
    );
  }
}

class _TimelineEntryTile extends StatelessWidget {
  const _TimelineEntryTile({
    required this.entry,
    required this.allScales,
    required this.selectedScales,
    required this.highlighted,
    required this.approximate,
    required this.onOpenEntry,
  });

  final DayReviewEntry entry;
  final List<DiaryScale> allScales;
  final List<DiaryScale> selectedScales;
  final bool highlighted;
  final bool approximate;
  final Future<void> Function(int id)? onOpenEntry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final number = NumberFormat('0.##', l.localeName);
    final minute = entry.eventMinuteOfDay;
    final timeLabel = minute != null
        ? _clock(minute)
        : approximate
        ? _periodLabel(l, entry.historicalEventPeriod)
        : '—';
    final note = entry.entry.note?.trim();
    final hasNote = note != null && note.isNotEmpty;
    final onOpen = onOpenEntry == null ? null : () => onOpenEntry!(entry.id);
    final label = _entryLabel(
      l,
      number,
      entry,
      selectedScales,
      allScales,
      timeLabel: timeLabel,
    );
    return Semantics(
      key: ValueKey('day-review-entry-${entry.id}'),
      container: true,
      button: onOpen != null,
      selected: highlighted,
      label: label,
      onTap: onOpen,
      excludeSemantics: true,
      child: Card.outlined(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: highlighted
            ? Color.lerp(colors.surface, colors.primary, .06)
            : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: highlighted ? colors.primary : colors.outlineVariant,
            width: highlighted ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onOpen,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 48,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2, right: 8),
                    child: Text(
                      timeLabel,
                      key: ValueKey('day-review-entry-time-${entry.id}'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (selectedScales.isNotEmpty)
                          _ScoreWrap(
                            entry: entry,
                            scales: selectedScales,
                            allScales: allScales,
                            number: number,
                            showNames: true,
                          ),
                        if (hasNote) ...[
                          if (selectedScales.isNotEmpty)
                            const SizedBox(height: 4),
                          Text(
                            note,
                            key: ValueKey('day-review-note-${entry.id}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreWrap extends StatelessWidget {
  const _ScoreWrap({
    required this.entry,
    required this.scales,
    required this.allScales,
    required this.number,
    required this.showNames,
    this.emptyLabel,
  });

  final DayReviewEntry entry;
  final List<DiaryScale> scales;
  final List<DiaryScale> allScales;
  final NumberFormat number;
  final bool showNames;
  final String? emptyLabel;

  @override
  Widget build(BuildContext context) {
    final values = <(DiaryScale, double)>[];
    for (final scale in scales) {
      final value = _entryValue(entry, scale.id, allScales);
      if (value != null) values.add((scale, value));
    }
    if (values.isEmpty) {
      if (emptyLabel == null) return const SizedBox.shrink();
      return Text(
        emptyLabel!,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
    }
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final (scale, value) in values)
          _ScoreChip(
            scale: scale,
            value: number.format(value),
            showName: showNames,
          ),
      ],
    );
  }
}

class _ScoreChip extends StatelessWidget {
  const _ScoreChip({
    required this.scale,
    required this.value,
    required this.showName,
  });

  final DiaryScale scale;
  final String value;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final ink = _seriesInk(Color(scale.color), colors);
    final name = diaryScaleName(l, scale);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DiaryScaleMarker(
            marker: scale.marker,
            color: ink.toARGB32(),
            size: 8,
          ),
          const SizedBox(width: 5),
          if (showName) ...[
            Flexible(
              child: Text(
                name,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            value,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
