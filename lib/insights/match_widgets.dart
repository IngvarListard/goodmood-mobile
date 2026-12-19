// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_presentation.dart';
import 'insight_matching.dart';
import 'insight_ui.dart';

/// Prototype cards use a white surface in light mode and a raised dark
/// surface in dark mode, both taken from the active Material 3 scheme.
Color matchCardSurface(ThemeData theme) => theme.brightness == Brightness.light
    ? theme.colorScheme.surfaceContainerLowest
    : theme.colorScheme.surfaceContainerHigh;

String matchScaleName(
  AppLocalizations l,
  List<DiaryScale> scales,
  String scaleId,
) {
  final scale = insightScaleById(scales, scaleId);
  if (scale != null) {
    try {
      return diaryScaleName(l, scale);
    } catch (_) {
      return scale.name ?? scaleId;
    }
  }
  return switch (scaleId) {
    'mood' => l.mood,
    'energy' => l.energy,
    'anxiety' => l.anxiety,
    'focus' => l.focus,
    'aggression' => l.aggression,
    _ => scaleId,
  };
}

String matchConditionLabel(
  AppLocalizations l,
  List<DiaryScale> scales,
  InsightConditionMatch item,
) {
  final name = matchScaleName(l, scales, item.condition.scaleId);
  final value = item.value;
  if (value == null) return l.matchConditionMissing(name);
  if (item.isInside) {
    return l.matchConditionInside(
      name,
      value,
      item.condition.from,
      item.condition.to,
    );
  }
  return l.matchConditionOutside(
    name,
    value,
    item.condition.from,
    item.condition.to,
    item.distance ?? 0,
  );
}

/// Reason shown on a carousel card, e.g. «Mood 6 (5–7) · Anxiety 7 (6–10)».
String matchReason(
  AppLocalizations l,
  List<DiaryScale> scales,
  List<InsightConditionMatch> conditions,
) => conditions.map((item) => matchConditionLabel(l, scales, item)).join(' · ');

/// Local day/time of the entry used for matching, e.g. «today, 09:40».
String formatMatchEventWhen(
  BuildContext context,
  DateTime eventAt,
  DateTime now,
) {
  final l = AppLocalizations.of(context)!;
  final locale = Localizations.localeOf(context).toString();
  final localEvent = eventAt.toLocal();
  final localNow = now.toLocal();
  final eventDay = DateTime.utc(
    localEvent.year,
    localEvent.month,
    localEvent.day,
  );
  final nowDay = DateTime.utc(localNow.year, localNow.month, localNow.day);
  final diff = nowDay.difference(eventDay).inDays;
  final dayLabel = switch (diff) {
    0 => l.matchDayToday,
    1 => l.matchDayYesterday,
    _ => DateFormat.MMMd(locale).format(localEvent),
  };
  final time = DateFormat.Hm(locale).format(localEvent);
  return '$dayLabel, $time';
}

class MatchConditionChip extends StatelessWidget {
  const MatchConditionChip({
    super.key,
    required this.item,
    required this.scales,
  });

  final InsightConditionMatch item;
  final List<DiaryScale> scales;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final outside = item.isOutside;
    final missing = item.missing;
    final background = missing
        ? colors.surfaceContainerHighest
        : outside
        ? colors.tertiaryContainer
        : colors.secondaryContainer;
    final foreground = missing
        ? colors.onSurfaceVariant
        : outside
        ? colors.onTertiaryContainer
        : colors.onSecondaryContainer;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              missing
                  ? Icons.info_outline
                  : outside
                  ? Icons.info_outline
                  : Icons.check,
              size: 14,
              color: foreground,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                matchConditionLabel(l, scales, item),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
