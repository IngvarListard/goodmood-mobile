import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import 'insight_card.dart';
import 'insight_detail_screen.dart';
import 'insight_repository.dart';
import 'insight_ui.dart';

class InsightTrashScreen extends StatefulWidget {
  const InsightTrashScreen({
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
  State<InsightTrashScreen> createState() => _InsightTrashScreenState();
}

class _InsightTrashScreenState extends State<InsightTrashScreen> {
  List<SavedInsight>? _items;
  List<DiaryScale> _scales = const [];
  bool _loading = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final items = await widget.store.readInsights(trashed: true);
      final scales = await loadInsightScales(widget.entries);
      final sorted = List<SavedInsight>.of(items)
        ..sort((a, b) {
          final at = a.trashedAt ?? a.updatedAt;
          final bt = b.trashedAt ?? b.updatedAt;
          final byTrashed = bt.compareTo(at);
          return byTrashed != 0 ? byTrashed : b.id.compareTo(a.id);
        });
      if (!mounted) return;
      setState(() {
        _items = sorted;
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
          trashed: true,
        ),
      ),
    );
    if (!mounted) return;
    if (result == InsightDetailAction.restored) {
      Navigator.of(context).pop(item.id);
      return;
    }
    await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = _items;
    return Scaffold(
      key: const ValueKey('insight-trash-screen'),
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          key: const ValueKey('insight-trash-back'),
          icon: const Icon(Icons.arrow_back),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(l.trash),
      ),
      body: SafeArea(
        top: false,
        child: _loading && items == null
            ? const Center(child: CircularProgressIndicator())
            : _error
            ? InsightReadError(message: l.libraryReadError, onRetry: _load)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  if (items == null || items.isEmpty)
                    InsightEmptyState(
                      icon: Icons.inbox_outlined,
                      title: l.libraryTrashEmptyTitle,
                      text: l.libraryTrashEmptyText,
                      children: [
                        FilledButton(
                          key: const ValueKey('insight-trash-back-to-library'),
                          onPressed: () => Navigator.of(context).maybePop(),
                          child: Text(l.libraryBackToLibrary),
                        ),
                      ],
                    )
                  else ...[
                    Text(
                      l.libraryTrashIntro,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      InsightCard(
                        insight: items[i],
                        scales: _scales,
                        showStatus: true,
                        showFooter: false,
                        deletedLabel: l.libraryTrashDeleted(
                          formatInsightDate(
                            context,
                            items[i].trashedAt ?? items[i].updatedAt,
                          ),
                        ),
                        onTap: () => _openDetail(items[i]),
                      ),
                    ],
                  ],
                ],
              ),
      ),
    );
  }
}
