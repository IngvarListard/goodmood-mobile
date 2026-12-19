// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import 'insight_repository.dart';
import 'insight_ui.dart';

class InsightCard extends StatelessWidget {
  const InsightCard({
    super.key,
    required this.insight,
    required this.scales,
    required this.onTap,
    this.onConditions,
    this.store,
    this.onHelpedChanged,
    this.showStatus = false,
    this.query = '',
    this.deletedLabel,
    this.showFooter = true,
  });

  final SavedInsight insight;
  final List<DiaryScale> scales;
  final VoidCallback onTap;
  final VoidCallback? onConditions;
  final InsightStore? store;
  final Future<void> Function()? onHelpedChanged;
  final bool showStatus;
  final String query;
  final String? deletedLabel;
  final bool showFooter;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final body = insightEffectiveText(insight);
    final preview = query.trim().isEmpty
        ? body
        : insightSearchExcerpt(body, query);
    final assigned = insightIsAssigned(insight);
    return Card.outlined(
      margin: EdgeInsets.zero,
      color: colors.surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('insight-card-${insight.id}'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (showStatus || deletedLabel != null)
                        InsightStatusChip(assigned: assigned),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            deletedLabel != null
                                ? Icons.delete_outline
                                : Icons.schedule,
                            size: 15,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              deletedLabel ??
                                  l.libraryUpdatedOn(
                                    formatInsightDate(
                                      context,
                                      insight.updatedAt,
                                    ),
                                  ),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    preview,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 16,
                      height: 1.45,
                    ),
                  ),
                  if (insight.conditions.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    InsightConditionChips(
                      conditions: insight.conditions,
                      scales: scales,
                      limit: 2,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (showFooter) ...[
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: ValueKey(
                          'insight-card-conditions-${insight.id}',
                        ),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          foregroundColor: colors.onSurfaceVariant,
                        ),
                        onPressed: onConditions,
                        icon: const Icon(Icons.tune, size: 18),
                        label: Text(
                          l.libraryConditions,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (store != null && onHelpedChanged != null)
                    Flexible(
                      child: InsightHelpedButton(
                        store: store!,
                        insightId: insight.id,
                        count: insight.helpedEvents.length,
                        onChanged: onHelpedChanged!,
                      ),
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
