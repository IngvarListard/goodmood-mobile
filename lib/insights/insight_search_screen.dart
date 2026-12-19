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
import 'insight_repository.dart';
import 'insight_ui.dart';

class InsightSearchScreen extends StatefulWidget {
  const InsightSearchScreen({
    super.key,
    required this.store,
    required this.entries,
    required this.openEntry,
    this.entryChanges,
    this.onChanged,
  });

  final InsightStore store;
  final EntryStore entries;
  final void Function(SavedEntry) openEntry;
  final ValueListenable<int>? entryChanges;
  final VoidCallback? onChanged;

  @override
  State<InsightSearchScreen> createState() => _InsightSearchScreenState();
}

class _InsightSearchScreenState extends State<InsightSearchScreen> {
  final TextEditingController _controller = TextEditingController();
  List<SavedInsight>? _items;
  List<DiaryScale> _scales = const [];
  bool _loading = true;
  bool _error = false;
  String _query = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final items = await widget.store.readInsights();
      final scales = await loadInsightScales(widget.entries);
      if (!mounted) return;
      setState(() {
        _items = items;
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

  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  void _onQueryChanged(String value) {
    final previous = _query;
    setState(() => _query = value);
    if (value.isEmpty && previous.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  void _clear() {
    if (_query.isNotEmpty && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openDetail(SavedInsight item) async {
    await Navigator.of(context).push<InsightDetailAction>(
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
    if (mounted) await _load(silent: true);
  }

  Future<void> _quickConditions(SavedInsight item) async {
    if (_busy) return;
    if (_scales.isEmpty) {
      final scales = await loadInsightScales(widget.entries);
      if (mounted) setState(() => _scales = scales);
    }
    if (!mounted) return;
    final result = await Navigator.of(context).push<List<InsightCondition>>(
      MaterialPageRoute(
        builder: (_) => ConditionsEditor(
          initialConditions: List<InsightCondition>.of(item.conditions),
          scales: _scales,
          readEntries: () => loadAllInsightEntries(widget.entries),
          previewText: insightEffectiveText(item),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final l = AppLocalizations.of(context)!;
    final wasEmpty = item.conditions.isEmpty;
    setState(() => _busy = true);
    try {
      await widget.store.updateInsightConditions(item.id, result);
      widget.onChanged?.call();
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
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = _items;
    final normalized = _normalize(_query);
    var matches = const <SavedInsight>[];
    if (items != null && normalized.isNotEmpty) {
      matches = items
          .where(
            (item) =>
                _normalize(insightEffectiveText(item)).contains(normalized),
          )
          .toList()
        ..sort((a, b) {
          final byUpdated = b.updatedAt.compareTo(a.updatedAt);
          return byUpdated != 0 ? byUpdated : b.id.compareTo(a.id);
        });
    }
    return Scaffold(
      key: const ValueKey('insight-search-screen'),
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        title: Text(l.insightSearchTitle),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: TextField(
                key: const ValueKey('insight-search-field'),
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onQueryChanged,
                decoration: InputDecoration(
                  hintText: l.insightSearchPlaceholder,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          key: const ValueKey('insight-search-clear'),
                          tooltip: l.insightSearchClear,
                          onPressed: _clear,
                          icon: const Icon(Icons.close),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading && items == null
                  ? const Center(child: CircularProgressIndicator())
                  : _error
                  ? InsightReadError(
                      message: l.libraryReadError,
                      onRetry: _load,
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        if (_query.isEmpty)
                          InsightEmptyState(
                            icon: Icons.search,
                            title: l.insightSearchPromptTitle,
                            text: l.insightSearchPromptText,
                          )
                        else if (normalized.isEmpty)
                          InsightEmptyState(
                            icon: Icons.search,
                            title: l.insightSearchNeedWordTitle,
                            text: l.insightSearchNeedWordText,
                          )
                        else if (matches.isEmpty)
                          InsightEmptyState(
                            icon: Icons.search_off,
                            title: l.insightSearchEmptyTitle,
                            text: l.insightSearchEmptyText,
                            children: [
                              OutlinedButton(
                                key: const ValueKey(
                                  'insight-search-empty-clear',
                                ),
                                onPressed: _clear,
                                child: Text(l.insightSearchClear),
                              ),
                            ],
                          )
                        else ...[
                          Text(
                            l.insightSearchFoundCount(matches.length),
                            key: const ValueKey('insight-search-count'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < matches.length; i++) ...[
                            if (i > 0) const SizedBox(height: 10),
                            InsightCard(
                              insight: matches[i],
                              scales: _scales,
                              showStatus: true,
                              query: _query,
                              onTap: () => _openDetail(matches[i]),
                              onConditions: () => _quickConditions(matches[i]),
                              store: widget.store,
                              onHelpedChanged: _reloadSilent,
                            ),
                          ],
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
