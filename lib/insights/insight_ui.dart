import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_presentation.dart';
import 'insight_repository.dart';

/// Text shown for a thought. Untouched legacy rows keep their original
/// context and advice paragraphs in order until the author writes new text.
List<String> insightBodyParagraphs(SavedInsight insight) {
  final text = insight.text;
  if (text != null && text.trim().isNotEmpty) return [text];
  final paragraphs = <String>[];
  final context = insight.context;
  if (context != null && context.trim().isNotEmpty) paragraphs.add(context);
  for (final advice in insight.advice) {
    if (advice.trim().isNotEmpty) paragraphs.add(advice);
  }
  return paragraphs;
}

String insightEffectiveText(SavedInsight insight) =>
    insightBodyParagraphs(insight).join('\n\n');

List<String> insightLegacyParagraphs(SavedInsight insight) {
  final paragraphs = <String>[];
  final context = insight.context;
  if (context != null && context.trim().isNotEmpty) paragraphs.add(context);
  for (final advice in insight.advice) {
    if (advice.trim().isNotEmpty) paragraphs.add(advice);
  }
  return paragraphs;
}

bool insightIsAssigned(SavedInsight insight) => insight.conditions.isNotEmpty;

String formatInsightDate(BuildContext context, DateTime value) =>
    DateFormat.yMMMd(Localizations.localeOf(context).toString())
        .format(value.toLocal());

String formatInsightDateTime(BuildContext context, DateTime value) =>
    DateFormat.yMMMd(Localizations.localeOf(context).toString())
        .add_Hm()
        .format(value.toLocal());

String insightEntryDateLabel(BuildContext context, SavedEntry saved) {
  final date = DateFormat.yMMMd(Localizations.localeOf(context).toString())
      .format(saved.entry.date);
  final note = saved.entry.note?.trim();
  return note == null || note.isEmpty ? '$date · #${saved.id}' : '$date · $note';
}

String insightEntryDateTimeLabel(BuildContext context, SavedEntry saved) {
  final date = formatInsightDateTime(context, saved.entry.date);
  final note = saved.entry.note?.trim();
  return note == null || note.isEmpty
      ? '$date · ${AppLocalizations.of(context)!.libraryNoNote}'
      : '$date · $note';
}

/// Reads every active entry across all pages, newest first. Used when the
/// conditions editor or soft-link picker may need entries older than the
/// first seven distinct days.
Future<List<SavedEntry>> loadAllInsightEntries(EntryStore entries) async {
  final result = <SavedEntry>[];
  final seen = <int>{};
  DateTime? before;
  for (var pageIndex = 0; pageIndex < 1000; pageIndex++) {
    final page = await entries.readPage(before: before);
    if (page.isEmpty) break;
    var added = 0;
    for (final entry in page) {
      if (seen.add(entry.id)) {
        result.add(entry);
        added++;
      }
    }
    if (added == 0) break;
    var oldest = page.first.entry.date;
    for (final entry in page) {
      if (entry.entry.date.isBefore(oldest)) oldest = entry.entry.date;
    }
    if (before != null && !oldest.isBefore(before)) break;
    before = oldest;
  }
  return result;
}

Future<List<DiaryScale>> loadInsightScales(EntryStore entries) async {
  try {
    return await entries.scaleCatalog.readAll();
  } catch (_) {
    return const [];
  }
}

DiaryScale? insightScaleById(List<DiaryScale> scales, String id) {
  for (final scale in scales) {
    if (scale.id == id) return scale;
  }
  return null;
}

String insightScaleName(
  AppLocalizations l,
  List<DiaryScale> scales,
  String scaleId,
) {
  final scale = insightScaleById(scales, scaleId);
  if (scale == null) return scaleId;
  try {
    return diaryScaleName(l, scale);
  } catch (_) {
    return scale.name ?? scaleId;
  }
}

String insightConditionRange(InsightCondition condition) =>
    '${condition.from}–${condition.to}';

void showInsightSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      action: actionLabel != null && onAction != null
          ? SnackBarAction(label: actionLabel, onPressed: onAction)
          : null,
    ),
  );
}

String _normalizeQuery(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

String insightSearchExcerpt(String text, String query, {int maxLength = 180}) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (flat.length <= maxLength) return flat;
  final needle = _normalizeQuery(query);
  if (needle.isNotEmpty) {
    final index = flat.toLowerCase().indexOf(needle);
    if (index >= 0) {
      var start = index - 50;
      if (start < 0) start = 0;
      var end = start + maxLength;
      if (end > flat.length) {
        end = flat.length;
        start = end - maxLength;
        if (start < 0) start = 0;
      }
      final prefix = start > 0 ? '…' : '';
      final suffix = end < flat.length ? '…' : '';
      return '$prefix${flat.substring(start, end)}$suffix';
    }
  }
  return '${flat.substring(0, maxLength)}…';
}

/// Async scales for widgets that show condition labels; falls back to raw ids.
class InsightScaleLoader {
  InsightScaleLoader(this.entries);
  final EntryStore entries;

  Future<List<DiaryScale>> load() => loadInsightScales(entries);
}

class InsightStatusChip extends StatelessWidget {
  const InsightStatusChip({super.key, required this.assigned});

  final bool assigned;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: assigned
            ? colors.secondaryContainer
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(999),
        border: assigned
            ? null
            : Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            assigned ? Icons.lightbulb_outline : Icons.notes,
            size: 15,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: 5),
          Text(
            assigned ? l.libraryTabAssigned : l.libraryTabUnassigned,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class InsightConditionChips extends StatelessWidget {
  const InsightConditionChips({
    super.key,
    required this.conditions,
    required this.scales,
    this.limit,
  });

  final List<InsightCondition> conditions;
  final List<DiaryScale> scales;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    if (conditions.isEmpty) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final max = limit;
    final shown = max != null && conditions.length > max
        ? conditions.take(max).toList()
        : conditions;
    final hidden = conditions.length - shown.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final condition in shown)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              '${insightScaleName(l, scales, condition.scaleId)} '
              '${insightConditionRange(condition)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (hidden > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              '+$hidden',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

class InsightHelpedButton extends StatefulWidget {
  const InsightHelpedButton({
    super.key,
    required this.store,
    required this.insightId,
    required this.count,
    required this.onChanged,
    this.buttonKey,
  });

  final InsightStore store;
  final int insightId;
  final int count;
  final Future<void> Function() onChanged;
  final Key? buttonKey;

  @override
  State<InsightHelpedButton> createState() => _InsightHelpedButtonState();
}

class _InsightHelpedButtonState extends State<InsightHelpedButton> {
  bool _busy = false;

  Future<void> _add() async {
    if (_busy) return;
    final l = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      final event = await widget.store.addHelpedEvent(widget.insightId);
      await widget.onChanged();
      if (!mounted) return;
      showInsightSnack(
        context,
        l.libraryHelpedAdded,
        actionLabel: l.libraryUndo,
        onAction: () {
          unawaited(_undoAdded(event));
        },
      );
    } catch (_) {
      if (mounted) showInsightSnack(context, l.libraryHelpedError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undoAdded(InsightHelpedEvent event) async {
    try {
      await widget.store.removeHelpedEvent(widget.insightId, event.id);
      await widget.onChanged();
    } catch (_) {
      if (mounted) {
        showInsightSnack(
          context,
          AppLocalizations.of(context)!.libraryHelpedError,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final count = widget.count;
    return OutlinedButton(
      key: widget.buttonKey ?? ValueKey('insight-helped-${widget.insightId}'),
      onPressed: _busy ? null : _add,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        shape: const StadiumBorder(),
        side: BorderSide(color: colors.outlineVariant),
        visualDensity: VisualDensity.compact,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.thumb_up_outlined, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              l.libraryHelped,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (count > 0) ...[
            const SizedBox(width: 6),
            Container(
              key: ValueKey('insight-helped-count-${widget.insightId}'),
              constraints: const BoxConstraints(minWidth: 20),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$count',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class InsightEmptyState extends StatelessWidget {
  const InsightEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.children = const [],
  });

  final IconData icon;
  final String title;
  final String text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: colors.onSurface),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (children.isNotEmpty) ...[
            const SizedBox(height: 16),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              children[i],
            ],
          ],
        ],
      ),
    );
  }
}

class InsightReadError extends StatelessWidget {
  const InsightReadError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: Text(l.retry)),
          ],
        ),
      ),
    );
  }
}
