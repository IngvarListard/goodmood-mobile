import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import 'conditions_editor.dart';
import 'insight_card.dart';
import 'insight_detail_screen.dart';
import 'insight_form_screen.dart';
import 'insight_repository.dart';
import 'insight_search_screen.dart';
import 'insight_trash_screen.dart';
import 'insight_ui.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({
    super.key,
    required this.store,
    required this.entries,
    required this.openEntry,
    this.entryChanges,
    this.onChanged,
    this.onOpenMatches,
    this.onOpenNewInsight,
  });

  final InsightStore store;
  final EntryStore entries;
  final void Function(SavedEntry) openEntry;
  final ValueListenable<int>? entryChanges;
  final VoidCallback? onChanged;
  final VoidCallback? onOpenMatches;
  final VoidCallback? onOpenNewInsight;

  @override
  State<InsightsScreen> createState() => InsightsScreenState();
}

class InsightsScreenState extends State<InsightsScreen> {
  List<SavedInsight>? _items;
  int _trashCount = 0;
  List<DiaryScale> _scales = const [];
  bool _loading = true;
  bool _error = false;
  int _tab = 0;
  double _swipeDx = 0;
  bool _conditionsBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant InsightsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store ||
        oldWidget.entries != widget.entries) {
      _load();
    }
  }

  Future<void> reload() => _load(silent: _items != null);

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final results = await Future.wait<List<SavedInsight>>([
        widget.store.readInsights(),
        widget.store.readInsights(trashed: true),
      ]);
      final scales = await loadInsightScales(widget.entries);
      final active = List<SavedInsight>.of(results[0])
        ..sort((a, b) {
          final byUpdated = b.updatedAt.compareTo(a.updatedAt);
          return byUpdated != 0 ? byUpdated : b.id.compareTo(a.id);
        });
      if (!mounted) return;
      setState(() {
        _items = active;
        _trashCount = results[1].length;
        _scales = scales;
        _loading = false;
        _error = false;
      });
    } catch (_) {
      if (!mounted) return;
      if (silent) {
        setState(() => _loading = false);
      } else {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  Future<void> _reloadSilent() => _load(silent: true);

  Future<void> _newThought() async {
    if (widget.onOpenNewInsight != null) {
      widget.onOpenNewInsight!();
      return;
    }
    final saved = await openNewInsight(
      context,
      store: widget.store,
      entries: widget.entries,
    );
    if (saved == null || !mounted) return;
    setState(() => _tab = saved.conditions.isEmpty ? 1 : 0);
    widget.onChanged?.call();
    await _load(silent: true);
  }

  Future<void> _openSearch() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InsightSearchScreen(
          store: widget.store,
          entries: widget.entries,
          openEntry: widget.openEntry,
          entryChanges: widget.entryChanges,
          onChanged: widget.onChanged,
        ),
      ),
    );
    if (mounted) await _load(silent: true);
  }

  Future<void> _openTrash() async {
    final restoredId = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => InsightTrashScreen(
          store: widget.store,
          entries: widget.entries,
          openEntry: widget.openEntry,
          entryChanges: widget.entryChanges,
          onChanged: widget.onChanged,
        ),
      ),
    );
    if (!mounted) return;
    await _load(silent: true);
    if (!mounted || restoredId == null) return;
    SavedInsight? restored;
    for (final item in _items ?? const <SavedInsight>[]) {
      if (item.id == restoredId) {
        restored = item;
        break;
      }
    }
    if (restored != null) {
      setState(() => _tab = restored!.conditions.isEmpty ? 1 : 0);
    }
  }

  Future<void> _openDetail(SavedInsight item) async {
    final result = await Navigator.of(context).push<InsightDetailAction>(
      MaterialPageRoute(
        builder: (_) => InsightDetail(
          store: widget.store,
          entries: widget.entries,
          insight: item,
          openEntry: widget.openEntry,
          entryChanges: widget.entryChanges,
          onChanged: widget.onChanged,
          trashed: false,
        ),
      ),
    );
    if (!mounted) return;
    await _load(silent: true);
    if (!mounted || result != InsightDetailAction.trashed) return;
    final l = AppLocalizations.of(context)!;
    showInsightSnack(
      context,
      l.libraryTrashMoved,
      actionLabel: l.libraryUndo,
      onAction: () {
        unawaited(_undoTrash(item.id));
      },
    );
  }

  Future<void> _undoTrash(int id) async {
    try {
      await widget.store.restoreInsight(id);
      widget.onChanged?.call();
      if (!mounted) return;
      final restored = await widget.store.readInsightById(id);
      if (!mounted) return;
      if (restored != null) {
        setState(() => _tab = restored.conditions.isEmpty ? 1 : 0);
      }
      await _load(silent: true);
    } catch (_) {
      if (mounted) {
        showInsightSnack(
          context,
          AppLocalizations.of(context)!.libraryMutationError,
        );
      }
    }
  }

  Future<void> _quickConditions(SavedInsight item) async {
    if (_conditionsBusy) return;
    var scales = _scales;
    if (scales.isEmpty) {
      scales = await loadInsightScales(widget.entries);
      if (mounted) setState(() => _scales = scales);
    }
    if (!mounted) return;
    final result = await Navigator.of(context).push<List<InsightCondition>>(
      MaterialPageRoute(
        builder: (_) => ConditionsEditor(
          initialConditions: List<InsightCondition>.of(item.conditions),
          scales: scales,
          readEntries: () => loadAllInsightEntries(widget.entries),
          previewText: insightEffectiveText(item),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final l = AppLocalizations.of(context)!;
    final wasEmpty = item.conditions.isEmpty;
    setState(() => _conditionsBusy = true);
    try {
      await widget.store.updateInsightConditions(item.id, result);
      widget.onChanged?.call();
      if (!mounted) return;
      setState(() => _tab = result.isEmpty ? 1 : 0);
      await _load(silent: true);
      if (!mounted) return;
      showInsightSnack(
        context,
        result.isEmpty
            ? l.libraryConditionsCleared
            : wasEmpty
            ? l.libraryConditionsConfigured
            : l.libraryConditionsSaved,
      );
    } catch (_) {
      if (mounted) showInsightSnack(context, l.libraryMutationError);
    } finally {
      if (mounted) setState(() => _conditionsBusy = false);
    }
  }

  Widget _emptyForTab(AppLocalizations l, {required bool assigned}) {
    final children = <Widget>[
      OutlinedButton(
        key: ValueKey(assigned ? 'insight-go-unassigned' : 'insight-go-assigned'),
        onPressed: () => setState(() => _tab = assigned ? 1 : 0),
        child: Text(assigned ? l.libraryGoUnassigned : l.libraryGoAssigned),
      ),
      TextButton(
        key: const ValueKey('insight-empty-create'),
        onPressed: _newThought,
        child: Text(l.libraryNewThought),
      ),
    ];
    return InsightEmptyState(
      icon: assigned ? Icons.tune : Icons.notes,
      title: assigned
          ? l.libraryEmptyAssignedTitle
          : l.libraryEmptyUnassignedTitle,
      text: assigned
          ? l.libraryEmptyAssignedText
          : l.libraryEmptyUnassignedText,
      children: children,
    );
  }

  Widget _buildBody(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    if (_loading && _items == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error) {
      return InsightReadError(
        message: l.libraryReadError,
        onRetry: () => _load(),
      );
    }
    final items = _items ?? const <SavedInsight>[];
    if (items.isEmpty) {
      return ListView(
        key: PageStorageKey<String>('insight-library-tab-$_tab'),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          InsightEmptyState(
            icon: Icons.lightbulb_outline,
            title: l.libraryEmptyTitle,
            text: l.libraryEmptyText,
            children: [
              FilledButton.icon(
                key: const ValueKey('insight-empty-create'),
                onPressed: _newThought,
                icon: const Icon(Icons.add),
                label: Text(l.libraryCreateThought),
              ),
            ],
          ),
        ],
      );
    }
    final visible = items
        .where((item) => _tab == 0 ? item.conditions.isNotEmpty : item.conditions.isEmpty)
        .toList();
    return ListView(
      key: PageStorageKey<String>('insight-library-tab-$_tab'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (visible.isEmpty)
          _emptyForTab(l, assigned: _tab == 0)
        else
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            InsightCard(
              key: ValueKey('insight-list-card-${visible[i].id}'),
              insight: visible[i],
              scales: _scales,
              onTap: () => _openDetail(visible[i]),
              onConditions: () => _quickConditions(visible[i]),
              store: widget.store,
              onHelpedChanged: _reloadSilent,
            ),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final items = _items ?? const <SavedInsight>[];
    final assignedCount = items
        .where((item) => item.conditions.isNotEmpty)
        .length;
    final unassignedCount = items.length - assignedCount;
    return Scaffold(
      key: const ValueKey('insight-library-screen'),
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        title: Text(
          l.libraryTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            key: const ValueKey('insight-search-open'),
            tooltip: l.librarySearchTooltip,
            onPressed: _openSearch,
            icon: const Icon(Icons.search),
          ),
          IconButton(
            key: const ValueKey('insight-trash-open'),
            tooltip: _trashCount > 0
                ? l.libraryTrashBadgeSemantics(_trashCount)
                : l.libraryTrashTooltip,
            onPressed: _openTrash,
            icon: Badge.count(
              count: _trashCount,
              isLabelVisible: _trashCount > 0,
              child: const Icon(Icons.delete_outline),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('insight-new'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: _newThought,
                      icon: const Icon(Icons.add, size: 20),
                      label: Text(
                        l.libraryNewThought,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (widget.onOpenMatches != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const ValueKey('insight-open-matches'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: widget.onOpenMatches,
                      icon: const Icon(Icons.lightbulb_outline, size: 19),
                      label: Text(
                        l.libraryOpenMatches,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: _LibraryTabs(
                assigned: _tab == 0,
                assignedCount: assignedCount,
                unassignedCount: unassignedCount,
                assignedSemantics: l.libraryAssignedCount(assignedCount),
                unassignedSemantics: l.libraryUnassignedCount(unassignedCount),
                onAssigned: () => setState(() => _tab = 0),
                onUnassigned: () => setState(() => _tab = 1),
              ),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) => _swipeDx = 0,
                onHorizontalDragUpdate: (details) =>
                    _swipeDx += details.delta.dx,
                onHorizontalDragEnd: (_) {
                  final dx = _swipeDx;
                  _swipeDx = 0;
                  if (dx < -56 && _tab == 0) {
                    setState(() => _tab = 1);
                  } else if (dx > 56 && _tab == 1) {
                    setState(() => _tab = 0);
                  }
                },
                child: _buildBody(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryTabs extends StatelessWidget {
  const _LibraryTabs({
    required this.assigned,
    required this.assignedCount,
    required this.unassignedCount,
    required this.assignedSemantics,
    required this.unassignedSemantics,
    required this.onAssigned,
    required this.onUnassigned,
  });

  final bool assigned;
  final int assignedCount;
  final int unassignedCount;
  final String assignedSemantics;
  final String unassignedSemantics;
  final VoidCallback onAssigned;
  final VoidCallback onUnassigned;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: _LibraryTabButton(
              key: const ValueKey('insight-tab-assigned'),
              selected: assigned,
              label: l.libraryTabAssigned,
              count: assignedCount,
              semanticsLabel: assignedSemantics,
              onTap: onAssigned,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _LibraryTabButton(
              key: const ValueKey('insight-tab-unassigned'),
              selected: !assigned,
              label: l.libraryTabUnassigned,
              count: unassignedCount,
              semanticsLabel: unassignedSemantics,
              onTap: onUnassigned,
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryTabButton extends StatelessWidget {
  const _LibraryTabButton({
    super.key,
    required this.selected,
    required this.label,
    required this.count,
    required this.semanticsLabel,
    required this.onTap,
  });

  final bool selected;
  final String label;
  final int count;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel,
      child: Material(
        color: selected ? colors.surfaceContainerHighest : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: selected
              ? BorderSide(color: colors.primary)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$count',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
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
