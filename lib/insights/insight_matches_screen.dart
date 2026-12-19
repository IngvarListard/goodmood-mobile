import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import '../l10n/app_localizations.dart';
import '../scales/diary_scale.dart';
import 'insight_detail_screen.dart';
import 'insight_matching.dart';
import 'insight_repository.dart';
import 'insight_ui.dart';
import 'match_widgets.dart';

/// Vertical matches view: exact entries first, then near ones on request.
class InsightMatchesScreen extends StatefulWidget {
  const InsightMatchesScreen({
    super.key,
    required this.service,
    required this.store,
    required this.entries,
    required this.openEntry,
    this.entryChanges,
    this.onChanged,
    this.now,
    this.onNewEntry,
  });

  final InsightMatchService service;
  final InsightStore store;
  final EntryStore entries;
  final void Function(SavedEntry entry) openEntry;
  final ValueListenable<int>? entryChanges;
  final VoidCallback? onChanged;
  final DateTime Function()? now;
  final VoidCallback? onNewEntry;

  @override
  State<InsightMatchesScreen> createState() => _InsightMatchesScreenState();
}

class _InsightMatchesScreenState extends State<InsightMatchesScreen>
    with WidgetsBindingObserver {
  InsightMatches? _data;
  List<DiaryScale> _scales = const [];
  bool _loading = true;
  bool _error = false;
  int _generation = 0;
  Timer? _refreshTimer;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.entryChanges?.addListener(_onEntryChanged);
    _loadScales();
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant InsightMatchesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entryChanges != widget.entryChanges) {
      oldWidget.entryChanges?.removeListener(_onEntryChanged);
      widget.entryChanges?.addListener(_onEntryChanged);
    }
    if (oldWidget.entries != widget.entries) {
      _loadScales();
    }
    if (oldWidget.service != widget.service) {
      _load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    widget.entryChanges?.removeListener(_onEntryChanged);
    super.dispose();
  }

  void _onEntryChanged() {
    if (mounted) _load();
  }

  Future<void> _loadScales() async {
    final scales = await loadInsightScales(widget.entries);
    if (mounted) setState(() => _scales = scales);
  }

  Future<void> _load({bool showSpinner = false}) async {
    final generation = ++_generation;
    if (showSpinner && mounted) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final data = await widget.service.readMatches(
        now: _now(),
        includeNear: true,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _data = data;
        _loading = false;
        _error = false;
      });
      _scheduleRefresh(data);
    } catch (_) {
      if (!mounted || generation != _generation) return;
      _refreshTimer?.cancel();
      setState(() {
        _data = null;
        _loading = false;
        _error = true;
      });
    }
  }

  void _scheduleRefresh(InsightMatches data) {
    _refreshTimer?.cancel();
    final now = _now().toLocal();
    var target = DateTime(now.year, now.month, now.day + 1);
    final expiry = data.expiresAt?.toLocal();
    if (expiry != null) {
      if (!expiry.isAfter(now)) {
        unawaited(_load());
        return;
      }
      if (expiry.isBefore(target)) target = expiry;
    }
    var delay = target.difference(now);
    if (delay.isNegative) delay = const Duration(seconds: 1);
    _refreshTimer = Timer(delay + const Duration(milliseconds: 50), () {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _openInsight(SavedInsight insight) async {
    final result = await Navigator.of(context).push<InsightDetailAction>(
      MaterialPageRoute(
        builder: (_) => InsightDetail(
          store: widget.store,
          entries: widget.entries,
          insight: insight,
          openEntry: widget.openEntry,
          entryChanges: widget.entryChanges,
          onChanged: widget.onChanged,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    if (result != null) widget.onChanged?.call();
  }

  Future<void> _helpedChanged() async {
    await _load();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      key: const ValueKey('insight-matches-screen'),
      appBar: AppBar(title: Text(l.matchTitle)),
      body: SafeArea(child: _body(context, l)),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l) {
    if (_loading && _data == null && !_error) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.matchReadError, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton(
                key: const ValueKey('insight-matches-retry'),
                onPressed: () => _load(showSpinner: true),
                child: Text(l.retry),
              ),
            ],
          ),
        ),
      );
    }
    final data = _data;
    if (data == null || !data.hasSource || data.basis == null) {
      return SingleChildScrollView(
        child: KeyedSubtree(
          key: const ValueKey('insight-matches-empty'),
          child: InsightEmptyState(
            icon: Icons.edit_note,
            title: l.matchNoSourceTitle,
            text: l.matchNoSourceText,
            children: [
              if (widget.onNewEntry != null)
                FilledButton.icon(
                  key: const ValueKey('insight-matches-new-entry'),
                  onPressed: widget.onNewEntry,
                  icon: const Icon(Icons.add),
                  label: Text(l.newEntry),
                ),
            ],
          ),
        ),
      );
    }
    final basis = data.basis!;
    final exact = data.visibleExact;
    final near = data.visibleNear;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _BasisCard(data: data, basis: basis, scales: _scales),
        const SizedBox(height: 16),
        Column(
          key: const ValueKey('insight-matches-exact'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(title: l.matchExactSection, count: exact.length),
            const SizedBox(height: 8),
            if (exact.isEmpty)
              _EmptySection(text: l.matchExactEmpty)
            else
              for (final match in exact) ...[
                _MatchCard(
                  key: ValueKey(
                    'insight-matches-card-exact-${match.insight.id}',
                  ),
                  match: match,
                  scales: _scales,
                  store: widget.store,
                  helpedKey: ValueKey(
                    'insight-matches-helped-${match.insight.id}',
                  ),
                  onChanged: _helpedChanged,
                  onOpen: () => _openInsight(match.insight),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
        const SizedBox(height: 8),
        Column(
          key: const ValueKey('insight-matches-near'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(title: l.matchNearSection, count: near.length),
            const SizedBox(height: 4),
            Text(
              l.matchNearSubtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),
            if (near.isEmpty)
              _EmptySection(text: l.matchNearEmpty)
            else
              for (final match in near) ...[
                _MatchCard(
                  key: ValueKey(
                    'insight-matches-card-near-${match.insight.id}',
                  ),
                  match: match,
                  scales: _scales,
                  store: widget.store,
                  helpedKey: ValueKey(
                    'insight-matches-helped-${match.insight.id}',
                  ),
                  onChanged: _helpedChanged,
                  onOpen: () => _openInsight(match.insight),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
        const SizedBox(height: 6),
        Text(
          l.matchFootNote,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _BasisCard extends StatelessWidget {
  const _BasisCard({
    required this.data,
    required this.basis,
    required this.scales,
  });

  final InsightMatches data;
  final InsightMatchBasis basis;
  final List<DiaryScale> scales;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final when = formatMatchEventWhen(context, basis.eventAt, data.now);
    final orderedScales = scales.where((scale) => scale.id != summaryScaleId);
    final seen = <String>{};
    final ratingChips = <Widget>[];
    for (final scale in orderedScales) {
      final value = basis.ratings[scale.id];
      if (value == null) continue;
      seen.add(scale.id);
      ratingChips.add(
        _RatingChip(text: '${matchScaleName(l, scales, scale.id)} $value'),
      );
    }
    for (final entry in basis.ratings.entries) {
      if (!seen.add(entry.key)) continue;
      ratingChips.add(
        _RatingChip(
          text: '${matchScaleName(l, scales, entry.key)} ${entry.value}',
        ),
      );
    }
    return Container(
      key: const ValueKey('insight-matches-basis'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: matchCardSurface(theme),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.edit_note,
                  size: 20,
                  color: colors.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.matchSourceLabel,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l.matchBasisLatest(when),
                      key: const ValueKey('insight-matches-source'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (ratingChips.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: ratingChips),
          ],
          const SizedBox(height: 10),
          Divider(height: 1, color: colors.outlineVariant),
          const SizedBox(height: 9),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 16,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l.matchBasisNote,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RatingChip extends StatelessWidget {
  const _RatingChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: colors.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: matchCardSurface(theme),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({
    super.key,
    required this.match,
    required this.scales,
    required this.store,
    required this.helpedKey,
    required this.onChanged,
    required this.onOpen,
  });

  final InsightMatch match;
  final List<DiaryScale> scales;
  final InsightStore store;
  final Key helpedKey;
  final Future<void> Function() onChanged;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insight = match.insight;
    return Material(
      color: matchCardSurface(theme),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (match.conditions.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final condition in match.conditions)
                      MatchConditionChip(item: condition, scales: scales),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Text(
                insightEffectiveText(insight),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 15,
                  height: 1.48,
                ),
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: colors.outlineVariant),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [
                  InsightHelpedButton(
                    store: store,
                    insightId: insight.id,
                    count: insight.helpedEvents.length,
                    buttonKey: helpedKey,
                    onChanged: onChanged,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l.carouselReadMore,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: colors.primary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
