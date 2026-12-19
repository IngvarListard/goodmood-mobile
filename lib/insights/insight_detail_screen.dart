import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import 'conditions_editor.dart';
import 'insight_form_screen.dart';
import 'insight_repository.dart';
import 'insight_ui.dart';

enum InsightDetailAction { trashed, restored }

class InsightDetail extends StatefulWidget {
  const InsightDetail({
    super.key,
    required this.store,
    required this.entries,
    required this.insight,
    required this.openEntry,
    this.entryChanges,
    this.onChanged,
    this.trashed = false,
  });

  final InsightStore store;
  final EntryStore entries;
  final SavedInsight insight;
  final void Function(SavedEntry) openEntry;
  final ValueListenable<int>? entryChanges;
  final VoidCallback? onChanged;
  final bool trashed;

  @override
  State<InsightDetail> createState() => _InsightDetailState();
}

class _InsightDetailState extends State<InsightDetail> {
  late SavedInsight _insight;
  late bool _trashed;
  Future<SavedEntry?>? _link;
  List<DiaryScale> _scales = const [];
  bool _busy = false;
  final Set<int> _removingHelped = {};

  @override
  void initState() {
    super.initState();
    _insight = widget.insight;
    _trashed = widget.trashed || widget.insight.trashedAt != null;
    _link = _readLink();
    widget.entryChanges?.addListener(_refreshLink);
    _loadScales();
  }

  @override
  void dispose() {
    widget.entryChanges?.removeListener(_refreshLink);
    super.dispose();
  }

  void _refreshLink() {
    if (!mounted) return;
    setState(() {
      _link = _readLink();
    });
  }

  Future<void> _loadScales() async {
    final scales = await loadInsightScales(widget.entries);
    if (mounted) setState(() => _scales = scales);
  }

  Future<SavedEntry?>? _readLink() => _insight.entryId == null
      ? null
      : widget.entries.readById(_insight.entryId!);

  Future<void> _reloadInsight() async {
    final updated = await widget.store.readInsightById(_insight.id);
    if (updated != null && mounted) {
      setState(() {
        _insight = updated;
        _trashed = updated.trashedAt != null;
        _link = _readLink();
      });
    }
  }

  Future<void> _reloadAfterHelped() => _reloadInsight();

  Future<void> _edit() async {
    if (_busy) return;
    final result = await Navigator.of(context).push<SavedInsight>(
      MaterialPageRoute(
        builder: (_) => InsightFormScreen(
          store: widget.store,
          entries: widget.entries,
          original: _insight,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _insight = result;
        _link = _readLink();
      });
      widget.onChanged?.call();
    }
  }

  Future<void> _editConditions() async {
    if (_busy) return;
    if (_scales.isEmpty) await _loadScales();
    if (!mounted) return;
    final result = await Navigator.of(context).push<List<InsightCondition>>(
      MaterialPageRoute(
        builder: (_) => ConditionsEditor(
          initialConditions: List<InsightCondition>.of(_insight.conditions),
          scales: _scales,
          readEntries: () => loadAllInsightEntries(widget.entries),
          previewText: insightEffectiveText(_insight),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final l = AppLocalizations.of(context)!;
    final wasEmpty = _insight.conditions.isEmpty;
    setState(() => _busy = true);
    try {
      final updated = await widget.store.updateInsightConditions(
        _insight.id,
        result,
      );
      if (!mounted) return;
      setState(() {
        _insight = updated;
        _busy = false;
      });
      widget.onChanged?.call();
      showInsightSnack(
        context,
        result.isEmpty
            ? l.libraryConditionsCleared
            : wasEmpty
            ? l.libraryConditionsConfigured
            : l.libraryConditionsSaved,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showInsightSnack(context, l.libraryMutationError);
      }
    }
  }

  Future<void> _delete() async {
    if (_busy) return;
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.libraryDeleteTitle),
        content: Text(l.libraryDeleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.moveToTrash),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.store.trashInsight(_insight.id);
      widget.onChanged?.call();
      if (!mounted) return;
      Navigator.of(context).pop(InsightDetailAction.trashed);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showInsightSnack(context, l.libraryMutationError);
      }
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    final l = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      await widget.store.restoreInsight(_insight.id);
      widget.onChanged?.call();
      if (!mounted) return;
      showInsightSnack(context, l.libraryTrashRestored);
      Navigator.of(context).pop(InsightDetailAction.restored);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showInsightSnack(context, l.libraryMutationError);
      }
    }
  }

  Future<void> _removeHelped(InsightHelpedEvent event) async {
    if (_removingHelped.contains(event.id)) return;
    final l = AppLocalizations.of(context)!;
    setState(() => _removingHelped.add(event.id));
    try {
      await widget.store.removeHelpedEvent(_insight.id, event.id);
      await _reloadInsight();
      if (!mounted) return;
      showInsightSnack(
        context,
        l.libraryHelpedRemoved,
        actionLabel: l.libraryUndo,
        onAction: () {
          unawaited(_undoRemoveHelped());
        },
      );
    } catch (_) {
      if (mounted) showInsightSnack(context, l.libraryHelpedError);
    } finally {
      if (mounted) setState(() => _removingHelped.remove(event.id));
    }
  }

  Future<void> _undoRemoveHelped() async {
    try {
      await widget.store.addHelpedEvent(_insight.id);
      await _reloadInsight();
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final paragraphs = insightBodyParagraphs(_insight);
    final identity = _insight.identity?.trim();
    final updatedSeparately =
        _insight.updatedAt.isAfter(_insight.createdAt);
    final dates =
        '${l.libraryCreated(formatInsightDateTime(context, _insight.createdAt))}'
        '${updatedSeparately ? ' · ${l.libraryUpdatedOn(formatInsightDateTime(context, _insight.updatedAt))}' : ''}';
    return Scaffold(
      key: const ValueKey('insight-detail-screen'),
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('insight-detail-back'),
          icon: const Icon(Icons.arrow_back),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          _trashed ? l.libraryDetailTrashedTitle : l.libraryDetailTitle,
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            if (_trashed) ...[
              Card.outlined(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.delete_outline, color: colors.onSurfaceVariant),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.libraryTrashBannerTitle,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l.libraryTrashBannerText(
                                    formatInsightDateTime(
                                      context,
                                      _insight.trashedAt ?? _insight.updatedAt,
                                    ),
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const ValueKey('insight-detail-restore'),
                        onPressed: _busy ? null : _restore,
                        icon: const Icon(Icons.restore),
                        label: Text(l.restore),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ] else ...[
              Align(
                alignment: Alignment.centerLeft,
                child: InsightStatusChip(
                  assigned: insightIsAssigned(_insight),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < paragraphs.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    Text(
                      paragraphs[i],
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 17,
                        height: 1.6,
                      ),
                    ),
                  ],
                  if (identity != null && identity.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      l.libraryLegacyIdentity,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(identity, style: theme.textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              dates,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (!_trashed) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const ValueKey('insight-detail-edit'),
                onPressed: _busy ? null : _edit,
                icon: const Icon(Icons.edit_outlined),
                label: Text(l.edit),
              ),
            ],
            const SizedBox(height: 16),
            Card.outlined(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.tune, size: 20, color: colors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l.libraryConditions,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!_trashed)
                          TextButton(
                            key: const ValueKey('insight-detail-conditions'),
                            onPressed: _busy ? null : _editConditions,
                            child: Text(
                              _insight.conditions.isEmpty
                                  ? l.libraryAdd
                                  : l.libraryChange,
                            ),
                          ),
                      ],
                    ),
                    if (_insight.conditions.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _trashed
                              ? l.libraryNoConditionsTrashed
                              : l.libraryNoConditions,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < _insight.conditions.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        _ConditionRow(
                          key: ValueKey(
                            'insight-detail-condition-${_insight.conditions[i].scaleId}',
                          ),
                          condition: _insight.conditions[i],
                          scales: _scales,
                        ),
                      ],
                  ],
                ),
              ),
            ),
            if (_insight.entryId != null) ...[
              const SizedBox(height: 12),
              Card.outlined(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.link, size: 20, color: colors.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l.libraryLinkedEntry,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FutureBuilder<SavedEntry?>(
                        future: _link,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState != ConnectionState.done) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: LinearProgressIndicator(),
                            );
                          }
                          if (snapshot.hasError) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.libraryLinkedEntryError,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.error,
                                  ),
                                ),
                                TextButton(
                                  key: const ValueKey('insight-entry-retry'),
                                  onPressed: _refreshLink,
                                  child: Text(l.retry),
                                ),
                              ],
                            );
                          }
                          final entry = snapshot.data;
                          if (entry == null) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.libraryLinkedEntryMissingTitle,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l.libraryLinkedEntryMissingText,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            );
                          }
                          return Material(
                            color: colors.surfaceContainerLowest,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: colors.outlineVariant,
                              ),
                            ),
                            child: InkWell(
                              key: const ValueKey('insight-entry-link'),
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => widget.openEntry(entry),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        insightEntryDateLabel(context, entry),
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Icon(Icons.chevron_right),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l.libraryLinkedEntryNote,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card.outlined(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.thumb_up_outlined,
                          size: 20,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l.libraryHelped,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_insight.helpedEvents.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              l.libraryHelpedCount(
                                _insight.helpedEvents.length,
                              ),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _trashed
                          ? l.libraryHelpedNoteTrashed
                          : l.libraryHelpedNote,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (!_trashed) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: InsightHelpedButton(
                          store: widget.store,
                          insightId: _insight.id,
                          count: _insight.helpedEvents.length,
                          onChanged: _reloadAfterHelped,
                          buttonKey: const ValueKey('insight-detail-helped'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (_insight.helpedEvents.isEmpty)
                      Text(
                        l.libraryHelpedEmpty,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    else
                      Column(
                        key: const ValueKey('insight-helped-history'),
                        children: [
                          for (final event in _insight.helpedEvents)
                            Row(
                              key: ValueKey('insight-helped-event-${event.id}'),
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: colors.surfaceContainerHighest,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.thumb_up_outlined,
                                    size: 15,
                                    color: colors.onSurface,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    formatInsightDateTime(context, event.at),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                                if (!_trashed)
                                  IconButton(
                                    key: ValueKey(
                                      'insight-helped-remove-${event.id}',
                                    ),
                                    tooltip: l.libraryHelpedRemove(
                                      formatInsightDateTime(context, event.at),
                                    ),
                                    onPressed: _removingHelped.contains(event.id)
                                        ? null
                                        : () => _removeHelped(event),
                                    icon: const Icon(Icons.close, size: 18),
                                  ),
                              ],
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (!_trashed) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  key: const ValueKey('insight-detail-delete'),
                  style: TextButton.styleFrom(foregroundColor: colors.error),
                  onPressed: _busy ? null : _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l.moveToTrash),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConditionRow extends StatelessWidget {
  const _ConditionRow({
    super.key,
    required this.condition,
    required this.scales,
  });

  final InsightCondition condition;
  final List<DiaryScale> scales;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              insightScaleName(l, scales, condition.scaleId),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              insightConditionRange(condition),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
